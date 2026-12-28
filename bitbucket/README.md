# Bitbucket Pipelines

Pipelines de ejemplo para desplegar las APIs generadas por **Generate Service** con **Bitbucket Cloud**. A diferencia de los otros proveedores, Bitbucket usa **un solo archivo** [`bitbucket-pipelines.yml`](bitbucket-pipelines.yml) en la raíz del repo, con un pipeline `custom` por destino: `docker`, `tomcat`, `wildfly`, `weblogic`, `kubernetes`.

Cada pipeline descarga el proyecto con la imagen `lorenzolince/generate-devops` y lo despliega en el destino. La imagen entrega el código ya compilado desde el backend de Generate Service; el pipeline solo lo publica.

## Runner self-hosted (Linux Shell)

Los pipelines corren en un **runner self-hosted**, porque despliegan contra tus servidores. Bitbucket ofrece dos tipos de runner:

- **Docker runner** (por defecto): cada paso corre aislado y usa *docker-in-docker*. **No sirve aquí**, porque el contenedor del micro quedaría dentro del dind, no en tu host.
- **Linux Shell runner** (el que usan estos ejemplos): los pasos corren en el entorno del runner; con el **socket del host montado**, `docker run` levanta el contenedor en tu host, como en los demás proveedores.

Monta un Shell runner en Docker (imagen oficial `docker-public.packages.atlassian.com/sox/atlassian/bitbucket-pipelines-runner:latest`) con:

- `RUNTIME=linux-shell` y las etiquetas `self.hosted`, `linux.shell`.
- El **socket del host** montado: `-v /var/run/docker.sock:/var/run/docker.sock`.
- `docker` CLI, `docker compose` (plugin v2), `curl`, `git` dentro de la imagen (añádelos con un `Dockerfile` propio sobre la oficial). `kubectl` y `helm` los instala el propio pipeline de Kubernetes.

Créalo en **Repository settings → Runners → Add runner** (elige *Linux Shell*); Bitbucket te da el `docker run` con el token de registro. Cada pipeline declara `runs-on: [self.hosted, linux.shell]`.

> Habilitar Pipelines requiere la **verificación en dos pasos propia de Bitbucket** (Personal Bitbucket settings → Two-step verification), distinta del 2FA de la cuenta Atlassian.

## Variables y secretos

Defínelos en **Repository settings → Pipelines → Repository variables** (marca como *Secured* las contraseñas):

| Destino | Variables | Secretos |
|---|---|---|
| `docker` | — (usa los parámetros `DOCKER_PORT`, `ARTEFACT`); `HEALTH_HOST` (opcional, por defecto `localhost`) | — |
| `tomcat` | `TOMCAT_URL` (p. ej. `http://tomcat:8080`), `TOMCAT_USER` | `TOMCAT_PASSWORD` (rol `manager-script`) |
| `wildfly` | `WILDFLY_MANAGEMENT` (`http://host:9990/management`), `WILDFLY_URL` (`http://host:8080`), `WILDFLY_USER` | `WILDFLY_PASSWORD` |
| `weblogic` | `WEBLOGIC_URL` (`http://host:7001`), `WEBLOGIC_TARGET` (`AdminServer`), `WEBLOGIC_USER` | `WEBLOGIC_PASSWORD` |
| `kubernetes` | `REGISTRY`, `K8S_NAMESPACE`, `K8S_PORT`, `K8S_SERVICE_TYPE` (`LoadBalancer`/`NodePort`/`ClusterIP`, por defecto `LoadBalancer`), `K8S_HEALTH_URL` (opcional), `PULL_SECRET` (opcional, registro privado), `UI_ENABLED` (opcional, activa Swagger), `REGISTRY_USER` | `REGISTRY_PASSWORD`, `KUBECONFIG_B64` (kubeconfig en base64) |

El destino **Kubernetes** usa el chart mínimo de [`kubernetes/`](../kubernetes/) (en la raíz de este repo): copia esa carpeta a la raíz de tu repo, junto a `bitbucket-pipelines.yml`. La base de datos de los WAR (Tomcat/WildFly/WebLogic) la provee el servidor por JNDI.

## Disparar desde Generate Service (o por API)

Bitbucket no expone una "URL de trigger" por pipeline: se dispara con su **API REST de Pipelines**, disponible por defecto una vez habilitado Pipelines.

```
POST https://api.bitbucket.org/2.0/repositories/{workspace}/{repo}/pipelines
Authorization: Basic <base64("correo:API_TOKEN")>
Content-Type: application/json

{
  "target": {
    "type": "pipeline_ref_target",
    "ref_type": "branch",
    "ref_name": "main",
    "selector": { "type": "custom", "pattern": "docker" }
  },
  "variables": [
    { "key": "PROJECT", "value": "<lo pone Generate Service>" }
  ]
}
```

- El `selector.pattern` elige el destino (`docker`, `tomcat`, `wildfly`, `weblogic`, `kubernetes`).
- La autenticación es **Basic** con un **API token con scopes** de Atlassian (los *App passwords* fueron retirados): créalo en `id.atlassian.com/manage-profile/security/api-tokens` → *Create API token with scopes* → app **Bitbucket**, con permisos de *Repository* y *Pipeline*. El header es `Basic` de `correo:token` en base64.
- En la integración CI/CD de Generate Service: método `POST`, autenticación por token con el valor `Basic <base64>`, tipo de parámetro **JSON** y esta plantilla (el `PROJECT` se rellena solo; para Docker añade `DOCKER_PORT` y `ARTEFACT` al array `variables`).

Documentación oficial: [Bitbucket Cloud REST API — Pipelines](https://developer.atlassian.com/cloud/bitbucket/rest/api-group-pipelines/).
