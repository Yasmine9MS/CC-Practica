
#!/usr/bin/env bash
set -Eeuo pipefail

NEW_TAG="${1:?Usage: deploy-blue-green.sh IMAGE_TAG}"

cd /opt/cryptosim

STATE_DIR="deployment-state"
ACTIVE_COLOR_FILE="$STATE_DIR/active-color"
ACTIVE_CONFIG="$STATE_DIR/active-upstream.conf"

mkdir -p "$STATE_DIR"

DEPLOYMENT_SUCCESS=0
SWITCH_ATTEMPTED=0
UPDATER_UPDATE_STARTED=0

PREVIOUS_CONFIG=""
PREVIOUS_UPDATER_TAG=""

get_image_tag() {
    local image

    image=$(docker inspect --format '{{.Config.Image}}' "$1")

    printf '%s\n' "${image##*:}"
}

# --------------------------------------------------
# 1. Register the existing production environment
# --------------------------------------------------

if [[ ! -s "$ACTIVE_COLOR_FILE" ]]; then

    echo "Registering existing deployment as Blue..."

    BLUE_TAG=$(get_image_tag cryptosim-frontend-1)
    MARKET_TAG=$(get_image_tag cryptosim-market-service-1)
    TRADING_TAG=$(get_image_tag cryptosim-trading-service-1)

    if [[ "$BLUE_TAG" != "$MARKET_TAG" || "$BLUE_TAG" != "$TRADING_TAG" ]]; then
        echo "ERROR: Existing Blue services do not share the same image tag."
        exit 1
    fi

    printf '%s\n' "$BLUE_TAG" > "$STATE_DIR/blue-image-tag"

    printf 'blue\n' > "$ACTIVE_COLOR_FILE"
fi

ACTIVE_COLOR=$(cat "$ACTIVE_COLOR_FILE")

case "$ACTIVE_COLOR" in
    blue)
        TARGET_COLOR="green"
        PROFILE_ARGS=(--profile green)
        SERVICES=(market-service-green trading-service-green frontend-green)
        ;;
    green)
        TARGET_COLOR="blue"
        PROFILE_ARGS=()
        SERVICES=(market-service trading-service frontend)
        ;;
    *)
        echo "ERROR: Invalid active color: $ACTIVE_COLOR"
        exit 1
        ;;
esac

BLUE_TAG=$(cat "$STATE_DIR/blue-image-tag")
GREEN_TAG=$(cat "$STATE_DIR/green-image-tag" 2>/dev/null || true)

if [[ "$TARGET_COLOR" == "green" ]]; then
    GREEN_TAG="$NEW_TAG"
else
    BLUE_TAG="$NEW_TAG"
fi

# IMAGE_TAG is used by the shared Market Updater.
export IMAGE_TAG="$NEW_TAG"
export BLUE_IMAGE_TAG="$BLUE_TAG"
export GREEN_IMAGE_TAG="${GREEN_TAG:-$NEW_TAG}"

# Ensure the active routing configuration exists.
if [[ ! -f "$ACTIVE_CONFIG" ]]; then
    cp "$STATE_DIR/${ACTIVE_COLOR}-upstream.conf" "$ACTIVE_CONFIG"
fi

PREVIOUS_UPDATER_TAG=$(get_image_tag cryptosim-market-updater-1)

# Save the previous Nginx configuration.
PREVIOUS_CONFIG=$(mktemp)
cp "$ACTIVE_CONFIG" "$PREVIOUS_CONFIG"

# --------------------------------------------------
# 2. Rollback handler
# --------------------------------------------------

rollback_on_exit() {
    local exit_code=$?

    trap - EXIT

    if [[ "$DEPLOYMENT_SUCCESS" != "1" ]]; then

        echo "Deployment failed. Starting rollback..."

        set +e

        # Restore the previous Nginx routing.
        if [[ "$SWITCH_ATTEMPTED" == "1" && -s "$PREVIOUS_CONFIG" ]]; then

            echo "Restoring previous Nginx route..."

            cp "$PREVIOUS_CONFIG" "$ACTIVE_CONFIG"

            if ! docker compose exec -T reverse-proxy nginx -t; then
                docker compose up -d --no-deps reverse-proxy
            fi

            docker compose exec -T reverse-proxy nginx -t &&
                docker compose exec -T reverse-proxy nginx -s reload
        fi

        # Restore the previous Market Updater version.
        if [[ "$UPDATER_UPDATE_STARTED" == "1" && -n "$PREVIOUS_UPDATER_TAG" ]]; then

            echo "Restoring Market Updater: $PREVIOUS_UPDATER_TAG"

            IMAGE_TAG="$PREVIOUS_UPDATER_TAG" \
                docker compose up -d --no-deps market-updater
        fi

        # Stop the failed candidate environment.
        echo "Stopping failed candidate environment..."

        docker compose "${PROFILE_ARGS[@]}" stop \
            "${SERVICES[@]}" >/dev/null 2>&1 || true

        echo "Rollback procedure finished."
    fi

    [[ -n "$PREVIOUS_CONFIG" ]] && rm -f "$PREVIOUS_CONFIG"

    exit "$exit_code"
}

trap rollback_on_exit EXIT

# --------------------------------------------------
# 3. Prepare the reverse proxy
# --------------------------------------------------

# --------------------------------------------------
# 3. Prepare and validate the reverse proxy
# --------------------------------------------------

echo "Validating Docker Compose configuration..."

docker compose config --quiet

echo "Testing Nginx configuration before replacing the proxy..."

docker compose run --rm --no-deps --entrypoint nginx reverse-proxy -t

echo "Preparing Nginx..."

docker compose up -d --no-deps reverse-proxy

docker compose exec -T reverse-proxy nginx -t
# --------------------------------------------------
# 4. Start the inactive environment
# --------------------------------------------------

echo "Deploying $TARGET_COLOR with image $NEW_TAG..."

docker compose "${PROFILE_ARGS[@]}" pull "${SERVICES[@]}"

docker compose "${PROFILE_ARGS[@]}" up -d \
    --no-deps \
    --force-recreate \
    "${SERVICES[@]}"

# --------------------------------------------------
# 5. Wait for candidate services to become healthy
# --------------------------------------------------

wait_for_healthy() {

    local deadline=$((SECONDS + 180))
    local service
    local container_id
    local status
    local all_healthy

    echo "Waiting for candidate services..."

    while (( SECONDS < deadline )); do

        all_healthy=true

        for service in "${SERVICES[@]}"; do

            container_id=$(docker compose "${PROFILE_ARGS[@]}" ps -q "$service")

            if [[ -z "$container_id" ]]; then
                all_healthy=false
                continue
            fi

            status=$(docker inspect \
                --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' \
                "$container_id")

            echo "$service: $status"

            if [[ "$status" != "healthy" ]]; then
                all_healthy=false
            fi

        done

        if [[ "$all_healthy" == "true" ]]; then
            return 0
        fi

        sleep 5
    done

    echo "ERROR: Candidate environment did not become healthy."

    docker compose "${PROFILE_ARGS[@]}" ps

    return 1
}

wait_for_healthy

# --------------------------------------------------
# 6. Update the shared Market Updater
# --------------------------------------------------

echo "Updating the shared Market Updater..."

UPDATER_UPDATE_STARTED=1

docker compose pull market-updater

docker compose up -d --no-deps market-updater

UPDATER_ID=""

for attempt in {1..12}; do

    UPDATER_ID=$(docker compose ps -q market-updater)

    if [[ -n "$UPDATER_ID" ]] &&
       [[ "$(docker inspect --format '{{.State.Status}}' "$UPDATER_ID")" == "running" ]]; then
        break
    fi

    sleep 5
done

if [[ -z "$UPDATER_ID" ]] ||
   [[ "$(docker inspect --format '{{.State.Status}}' "$UPDATER_ID")" != "running" ]]; then

    echo "ERROR: Market Updater failed to start."
    exit 1
fi

# Check that the updater remains alive.
UPDATER_RESTARTS=$(docker inspect --format '{{.RestartCount}}' "$UPDATER_ID")

for attempt in {1..3}; do

    sleep 5

    CURRENT_STATUS=$(docker inspect --format '{{.State.Status}}' "$UPDATER_ID")
    CURRENT_RESTARTS=$(docker inspect --format '{{.RestartCount}}' "$UPDATER_ID")

    if [[ "$CURRENT_STATUS" != "running" ]] ||
       [[ "$CURRENT_RESTARTS" != "$UPDATER_RESTARTS" ]]; then

        echo "ERROR: Market Updater is not stable."
        exit 1
    fi

done

# --------------------------------------------------
# 7. Switch Nginx to the new environment
# --------------------------------------------------

echo "Switching traffic to $TARGET_COLOR..."

SWITCH_ATTEMPTED=1

cp "$STATE_DIR/${TARGET_COLOR}-upstream.conf" "$ACTIVE_CONFIG.tmp"

mv -f "$ACTIVE_CONFIG.tmp" "$ACTIVE_CONFIG"

docker compose exec -T reverse-proxy nginx -t

docker compose exec -T reverse-proxy nginx -s reload

# --------------------------------------------------
# 8. Verify the application through Nginx
# --------------------------------------------------

verified=false

echo "Verifying the new environment through Nginx..."

for attempt in {1..10}; do

    if docker compose exec -T reverse-proxy \
        wget -q -T 8 -O /dev/null http://127.0.0.1/ &&
       docker compose exec -T reverse-proxy \
        wget -q -T 8 -O /dev/null http://127.0.0.1/api/market/cryptocurrencies; then

        verified=true
        break
    fi

    sleep 3
done

if [[ "$verified" != "true" ]]; then
    echo "ERROR: Application verification failed."
    exit 1
fi

# --------------------------------------------------
# 9. Persist the new active environment
# --------------------------------------------------

printf '%s\n' "$NEW_TAG" > "$STATE_DIR/${TARGET_COLOR}-image-tag.tmp"

mv -f "$STATE_DIR/${TARGET_COLOR}-image-tag.tmp" \
      "$STATE_DIR/${TARGET_COLOR}-image-tag"

printf '%s\n' "$NEW_TAG" > "$STATE_DIR/active-image-tag.tmp"

mv -f "$STATE_DIR/active-image-tag.tmp" \
      "$STATE_DIR/active-image-tag"

# Update the active color last.
printf '%s\n' "$TARGET_COLOR" > "$ACTIVE_COLOR_FILE.tmp"

mv -f "$ACTIVE_COLOR_FILE.tmp" "$ACTIVE_COLOR_FILE"

DEPLOYMENT_SUCCESS=1

echo "Previous environment: $ACTIVE_COLOR"
echo "Active environment: $TARGET_COLOR"
echo "Image tag: $NEW_TAG"

docker compose ps

echo "BLUE_GREEN_DEPLOYMENT_OK"
