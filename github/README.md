# GitHub Actions

Workflows de GitHub Actions para desplegar las APIs que genera Generate Service. Generate Service los dispara con la API **`repository_dispatch`**; un `push` al repositorio no ejecuta ningún despliegue.

| Archivo | Destino | Cómo despliega |
|---|---|---|
| [`workflows/docker.yml`](workflows/docker.yml) | Docker | `runDocker.sh` del proyecto en el Docker del runner |
| [`workflows/tomcat.yml`](workflows/tomcat.yml) | Tomcat | API del manager (`/manager/text/deploy`) con `curl` |
| [`workflows/wildfly.yml`](workflows/wildfly.yml) | WildFly | API HTTP de administración (puerto 9990, autenticación digest) |
| [`workflows/weblogic.yml`](workflows/weblogic.yml) | WebLogic | API REST de administración (`/management/weblogic/latest`) |
| [`workflows/kubernetes.yml`](workflows/kubernetes.yml) | Kubernetes | Imagen con el `Dockerfile` del proyecto, push a tu registro y `helm upgrade --install` con el chart mínimo de [`../kubernetes/`](../kubernetes/) |

Cada destino que expone HTTP comprueba al final que `/actuator/health` responda `UP`. Kubernetes confirma el despliegue con `rollout status` y, si indicas `K8S_HEALTH_URL`, también el health. Ninguno necesita Maven ni plugins para desplegar: el proyecto llega compilado por generate-devops. Kubernetes instala `helm` y `kubectl` en el job, no hace falta prepararlos en el runner.

## Requisitos

- Un **self-hosted runner**: los workflows despliegan en tu infraestructura (servidores de aplicaciones, clúster), así que el runner debe tener acceso de red a ellos. GitHub **desaconseja** los self-hosted runners en repositorios públicos; usa un repositorio **privado**.
- El runner necesita **Docker** (monta `/var/run/docker.sock`) para ejecutar generate-devops y, en Docker/Kubernetes, construir la imagen. Ejemplo con la imagen de comunidad [`myoung34/github-runner`](https://github.com/myoung34/docker-github-actions-runner):

  ```sh
  docker run -d --restart unless-stopped --name gh-runner \
    -e REPO_URL=https://github.com/<owner>/<repo> \
    -e RUNNER_TOKEN=<token de registro del repo> \
    -e LABELS=self-hosted \
    -v /var/run/docker.sock:/var/run/docker.sock \
    myoung34/github-runner:latest
  ```

- Ajusta `runs-on` en cada workflow a las **etiquetas** de tu runner (en los ejemplos, `[self-hosted]`).

## Preparar el repositorio en GitHub

1. Crea un repositorio **privado** y copia en él:
   - El contenido de [`workflows/`](workflows/) en `.github/workflows/`.
   - Para Kubernetes, la carpeta [`../kubernetes/`](../kubernetes/) del repositorio (chart y `env-to-values.sh`) en la raíz.
2. En **Settings → Secrets and variables → Actions → Variables**, crea las variables de tu infraestructura:

   | Variable | Para | Ejemplo |
   |---|---|---|
   | `API_ENDPOINT_RECEPTION` | Todos (opcional) | Solo para ambientes distintos de producción |
   | `TOMCAT_URL` | Tomcat | `http://tomcat.example.com:8080` |
   | `WILDFLY_MANAGEMENT`, `WILDFLY_URL` | WildFly | `http://wildfly.example.com:9990/management`, `http://wildfly.example.com:8080` |
   | `WEBLOGIC_URL`, `WEBLOGIC_TARGET` | WebLogic | `http://weblogic.example.com:7001`, `AdminServer` |
   | `REGISTRY`, `K8S_NAMESPACE`, `K8S_PORT` | Kubernetes | `registry.example.com`, `apis`, `8080` |
   | `K8S_SERVICE_TYPE`, `K8S_HEALTH_URL`, `PULL_SECRET`, `UI_ENABLED` | Kubernetes (opcional) | `LoadBalancer`, `http://api.example.com:8080`, nombre del Secret de registro, `true` para activar Swagger |

3. En **Settings → Secrets and variables → Actions → Secrets**, crea las credenciales:

   | Secreto | Para | Usuario |
   |---|---|---|
   | `TOMCAT_USER`, `TOMCAT_PASSWORD` | Tomcat | Con el rol `manager-script` en `tomcat-users.xml` |
   | `WILDFLY_USER`, `WILDFLY_PASSWORD` | WildFly | De administración (`add-user.sh`) |
   | `WEBLOGIC_USER`, `WEBLOGIC_PASSWORD` | WebLogic | Administrador del dominio |
   | `KUBECONFIG_B64` | Kubernetes | kubeconfig (en base64) de una cuenta con permiso en el namespace |
   | `REGISTRY_USER`, `REGISTRY_PASSWORD` | Kubernetes | Usuario con permiso de subida en tu registro de imágenes |

4. Crea un **token** para que Generate Service dispare el workflow: un *Personal Access Token* **fine-grained** con permiso `Contents: Read and write` sobre el repositorio (o un *classic* con el scope `repo`). Es el que registrarás en Generate Service.

## Registrar el pipeline en Generate Service

En **Configuraciones → CI/CD**, una integración por destino:

| Campo | Valor |
|---|---|
| Application server | `EMBEDDED` (Docker y Kubernetes), `TOMCAT`, `WILDFLY` o `WEBLOGIC` |
| HTTP method | `POST` |
| Pipeline URL | `https://api.github.com/repos/<owner>/<repo>/dispatches` |
| Authentication | **Token**. En el valor, antepón `Bearer ` al token: `Bearer github_pat_…` |
| How parameters are sent | **JSON** |
| Webhook | Sin webhook (Generate Service llega a `api.github.com` por HTTPS) |

GitHub exige el cuerpo **anidado** (`repository_dispatch`), así que en **Plantilla JSON** pega la de tu destino y marca el proyecto con `{{PROJECT}}` (Generate Service lo reemplaza al disparar). El `event_type` debe coincidir con el `types:` del workflow:

```jsonc
// Docker
{ "event_type": "docker", "client_payload": { "PROJECT": "{{PROJECT}}", "DOCKER_PORT": "8080", "ARTEFACT": "BINARY" } }
// Tomcat / WildFly / WebLogic
{ "event_type": "tomcat",   "client_payload": { "PROJECT": "{{PROJECT}}" } }
{ "event_type": "wildfly",  "client_payload": { "PROJECT": "{{PROJECT}}" } }
{ "event_type": "weblogic", "client_payload": { "PROJECT": "{{PROJECT}}" } }
// Kubernetes
{ "event_type": "kubernetes", "client_payload": { "PROJECT": "{{PROJECT}}" } }
```

GitHub responde `204` al aceptar el disparo; el resultado se ve en la pestaña **Actions** del repositorio.

## Notas

- **El valor del proyecto** (`{{PROJECT}}`) es una credencial temporal de descarga: los workflows lo guardan en un archivo y no lo imprimen en los logs.
- **Health en Kubernetes:** el Service `LoadBalancer` queda detrás de la IP que publique tu clúster, que puede no coincidir con `localhost`. Si quieres que el workflow compruebe el health, pon en `K8S_HEALTH_URL` la URL alcanzable desde el runner; si la dejas vacía, basta el `rollout status`.
- **Runner en contenedor:** si el runner corre en un contenedor y el servicio queda en el host (por ejemplo Docker Desktop), usa `host.docker.internal` o la IP del host en las URL de health (variables `HEALTH_HOST` en Docker, `K8S_HEALTH_URL` en Kubernetes).
- **UI de desarrollo:** el microservicio trae Swagger, GraphiQL y la consola WebSocket apagados. En Kubernetes, la variable `UI_ENABLED=true` los activa (el workflow los pasa al `helm`); en los demás destinos los controla tu servidor.
- **Lo que queda después del workflow:** la carpeta de trabajo se borra al terminar. En Docker quedan la imagen y el contenedor (`docker compose -p <nombre> down` los retira). En los servidores de aplicaciones queda la aplicación desplegada. En Kubernetes quedan el *release* de Helm (`helm uninstall <nombre> -n <namespace>`) y la imagen en tu registro.
- **WebLogic:** la API REST de administración viene activa desde la versión 12.2.1. Con tipos objeto de Oracle, el datasource debe tener desmarcado *Wrap Data Types*.
- **Kubernetes:** el chart de ejemplo pasa todas las variables del `.env` en claro al contenedor; en un ambiente real guarda las contraseñas en un Secret o en tu gestor de secretos.
