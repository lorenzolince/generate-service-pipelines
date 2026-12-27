# Azure DevOps Pipelines

Pipelines de ejemplo para desplegar las APIs generadas por **Generate Service** con **Azure DevOps**, un destino por archivo en [`pipelines/`](pipelines/): `docker`, `tomcat`, `wildfly`, `weblogic`, `kubernetes`.

Cada pipeline descarga el proyecto con la imagen `lorenzolince/generate-devops` y lo despliega en el destino. La imagen entrega el código ya compilado desde el backend de Generate Service; el pipeline solo lo publica.

## Agente self-hosted

Los pipelines corren en un **agente self-hosted** (pool propio), porque despliegan contra tus servidores. Montalo con Docker, por ejemplo con la imagen [`microsoft/azure-pipelines-agent`](https://github.com/microsoft/azure-pipelines-agent) o una propia basada en Ubuntu que incluya:

- `docker` (con el socket del host montado: `/var/run/docker.sock`) — para Docker y para construir la imagen en Kubernetes.
- `docker compose` (plugin v2) — el despliegue en Docker usa `docker compose up -d --build`.
- `kubectl` y `helm` — solo para el destino Kubernetes.
- `curl` — para el health y las APIs de administración.

Registra el agente en un pool (p. ej. `Default`) y ajusta `pool: { name: ... }` en cada YAML al nombre de tu pool.

> El agente necesita un **workdir compartido** con el host (misma ruta dentro y fuera del contenedor) para que `docker build`/`docker compose`, que corren en el daemon del host por el socket, vean los archivos del proyecto.

## Crear cada pipeline

En Azure DevOps: **Pipelines → New pipeline → Azure Repos Git → tu repo → Existing Azure Pipelines YAML file →** elige `pipelines/<destino>.yml`. Repite por destino. El primer run de cada pipeline **pide autorizar el recurso** (el pool); concédelo una vez.

Define las variables de cada pipeline en **Edit → Variables** (marca como secretas las contraseñas):

| Destino | Variables | Secretos |
|---|---|---|
| `docker` | — (usa los parámetros `DOCKER_PORT`, `ARTEFACT`) | — |
| `tomcat` | `TOMCAT_URL` (p. ej. `http://tomcat:8080`), `TOMCAT_USER` | `TOMCAT_PASSWORD` (rol `manager-script`) |
| `wildfly` | `WILDFLY_MANAGEMENT` (`http://host:9990/management`), `WILDFLY_URL` (`http://host:8080`), `WILDFLY_USER` | `WILDFLY_PASSWORD` |
| `weblogic` | `WEBLOGIC_URL` (`http://host:7001`), `WEBLOGIC_TARGET` (`AdminServer`), `WEBLOGIC_USER` | `WEBLOGIC_PASSWORD` |
| `kubernetes` | `REGISTRY`, `K8S_NAMESPACE`, `K8S_PORT`, `K8S_SERVICE_TYPE` (`LoadBalancer`/`NodePort`/`ClusterIP`), `K8S_HEALTH_URL` (opcional), `PULL_SECRET` (opcional, registro privado), `UI_ENABLED` (opcional, activa Swagger), `REGISTRY_USER` | `REGISTRY_PASSWORD`, `KUBECONFIG_B64` (kubeconfig en base64) |

El destino **Kubernetes** hace `checkout: self` para usar el chart mínimo de [`kubernetes/`](../kubernetes/) (en la raíz de este repo): copia esa carpeta a tu repo junto a `pipelines/`. La base de datos de los WAR (Tomcat/WildFly/WebLogic) la provee el servidor por JNDI.

## Disparar desde Generate Service (o por API)

Azure DevOps no expone una "URL de trigger" en la interfaz: se dispara con su **API REST de ejecuciones**, que está disponible por defecto en cuanto creas el pipeline.

```
POST https://dev.azure.com/{organización}/{proyecto}/_apis/pipelines/{pipelineId}/runs?api-version=7.1
Authorization: Basic <base64(":"+PAT)>
Content-Type: application/json

{ "templateParameters": { "PROJECT": "<lo pone Generate Service>" } }
```

- El `pipelineId` lo ves en la UI (la URL del pipeline trae `?definitionId=N`).
- El **PAT** (Personal Access Token) con permiso *Build: Read & execute* reemplaza a cualquier "token de job". El header es `Basic` del PAT codificado como `:token` en base64.
- En la integración CI/CD de Generate Service: método `POST`, autenticación por token con el valor `Basic <base64>`, tipo de parámetro JSON y esta plantilla (el `PROJECT` se rellena solo).

Documentación oficial: [Run Pipeline (Azure DevOps REST API)](https://learn.microsoft.com/en-us/rest/api/azure/devops/pipelines/runs/run-pipeline?view=azure-devops-rest-7.1).
