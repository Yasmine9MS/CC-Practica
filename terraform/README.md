# Evidencias — Hito 3 (Terraform y Patrón Reconciler)

## 1. Backend Remoto y Permisos

![Creación de la cuenta de almacenamiento para el estado remoto](evidencias/evidencias_1.png)

Creación de la cuenta de almacenamiento (`StorageV2`, `Standard_LRS`, `TLS1_2` y sin acceso público a blobs) en `northeurope` para alojar el estado remoto de Terraform.

![Asignación del rol Storage Blob Data Contributor sobre el almacenamiento del estado](evidencias/evidencias_3.png)

Asignación del rol **Storage Blob Data Contributor** al usuario autenticado sobre la cuenta de almacenamiento para operar con el backend remoto.

## 2. Estado Deseado (`terraform apply` y contenedores activos)

![Aprovisionamiento inicial con terraform apply](evidencias/evidencias_terraform_apply_activada.png)

Ejecución de `terraform apply` creando la infraestructura en `rg-cryptosim` (`swedencentral`), incluyendo la red, el disco de datos y la VM `vm-cryptosim` con su IP pública.

![Estado consistente sin cambios pendientes](evidencias/evidencias_terraform_estado_inicial.png)

Comprobación posterior al aprovisionamiento mediante `terraform plan`, confirmando que la infraestructura real coincide con el estado deseado (`No changes`).

![Contenedores en ejecución en la VM](evidencias/docker_compose_estado_evidencias.png)

Salida de `docker ps` en `vm-cryptosim`, mostrando los siete contenedores de CryptoSim en ejecución. PostgreSQL, Redis y Nginx aparecen con estado `healthy`.

## 3. Experimento del Patrón Reconciler

### Estado deseado de etiquetas

![Etiquetas iniciales del grupo de recursos](evidencias/evidencias_etiquetas.png)

Consulta de las etiquetas de `rg-cryptosim` antes de inducir la desviación. Se comprueba que únicamente están presentes las etiquetas declaradas en Terraform.

### Inducción de drift

![Modificación manual de etiquetas mediante CLI](evidencias/evidencias_drift.png)

Modificación manual de `rg-cryptosim` fuera de Terraform mediante `az group update`, añadiendo la etiqueta `drift_test=manual`.

### Fase de observación (`terraform plan`)

![Detección de drift en terraform plan](evidencias/evidencias_terraform_drift_detectado.png)

Salida de `terraform plan` detectando la desviación en `azurerm_resource_group.main` (`update in-place`) debido a la etiqueta manual no declarada.

### Fase de reconciliación (`terraform apply`)

![Reconciliación del estado mediante terraform apply](evidencias/evidencias_terraform_apply_reconciler_pattern.png)

Ejecución de `terraform apply`, eliminando `drift_test=manual` y restaurando el estado deseado del grupo de recursos.

![Verificación final sin diferencias](evidencias/evidencias_terraform_plan_ultimo.png)

Ejecución posterior de `terraform plan`, confirmando que la infraestructura vuelve a coincidir con la configuración declarada (`No changes`).

## 4. Destrucción de la infraestructura (`terraform destroy`)

![Destrucción de la infraestructura con terraform destroy](evidencias/evidencias_terraform_destruido.png)

Ejecución de `terraform destroy`, eliminando los 13 recursos administrados por Terraform. La operación finaliza correctamente con `Destroy complete! Resources: 13 destroyed.`

Se verificó posteriormente que el grupo `rg-cryptosim` ya no existía (`ResourceGroupNotFound`) y que no quedaban máquinas virtuales en la suscripción.

El backend remoto se conservó para mantener el estado de Terraform.