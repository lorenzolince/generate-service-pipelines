# GitLab CI/CD

Pipelines de GitLab para desplegar las APIs que genera Generate Service. Generate Service los dispara con la **trigger API** de GitLab; un `push` al repositorio no ejecuta nada.

| Archivo | Destino | Cómo despliega |
|---|---|---|
| [`.gitlab-ci.yml`](.gitlab-ci.yml) | — | Punto de entrada: solo corre por trigger, web o API, e incluye los demás |
| [`pipelines/common.yml`](pipelines/common.yml) | — | Plantilla común: ejecuta generate-devops en una carpeta propia del pipeline y la borra al terminar |
| [`pipelines/docker.yml`](pipelines/docker.yml) | Docker | `runDocker.sh` del proyecto (`docker compose up -d --build`) en el Docker del runner |
| [`pipelines/tomcat.yml`](pipelines/tomcat.yml) | Tomcat | API del manager (`/manager/text/deploy`) con `curl` |
| [`pipelines/wildfly.yml`](pipelines/wildfly.yml) | WildFly | API HTTP de administración (puerto 9990, autenticación digest) |
| [`pipelines/weblogic.yml`](pipelines/weblogic.yml) | WebLogic | API REST de administración (`/management/weblogic/latest`) |
| [`pipelines/kubernetes.yml`](pipelines/kubernetes.yml) | Kubernetes | Imagen con el `Dockerfile` del proyecto, push a tu registro y `helm upgrade --install` con el chart mínimo de [`../kubernetes/`](../kubernetes/) |

Cada pipeline espera a que `/actuator/health` de la API responda `UP` (Kubernetes espera el despliegue y, si indicas `K8S_HEALTH_URL`, también el health). Ninguno necesita Maven ni plugins para desplegar: el proyecto llega compilado por generate-devops. Kubernetes instala `helm` y `kubectl` en el job, no hace falta prepararlos en el runner.

## Requisitos

- Un **runner** con el ejecutor `docker`, que monte el Docker del servidor y una carpeta compartida. En su `config.toml`:

  ```toml
  [runners.docker]
    volumes = ["/var/run/docker.sock:/var/run/docker.sock", "/srv/gitlab-runner/data:/shared"]
  ```

  Los jobs ejecutan `docker run` con el Docker del servidor, así que los volúmenes se indican con la **ruta del servidor**. Por eso el pipeline usa dos variables para la misma carpeta: `HOST_BASE` (ruta en el servidor) y `JOB_BASE` (la misma vista desde el job, en `/shared`). Ajústalas si tu carpeta es otra.
- La **etiqueta** de tu runner en `tags` (en los ejemplos, `docker`).
- Desde el runner, acceso de red a tus servidores (Tomcat, WildFly, WebLogic) o a la API de tu clúster de Kubernetes y a tu registro de imágenes.

## Preparar el proyecto en GitLab

1. Crea un proyecto (puede ser privado) y copia en su raíz el contenido de esta carpeta: `.gitlab-ci.yml` y `pipelines/`. Para Kubernetes, copia también la carpeta [`../kubernetes/`](../kubernetes/) del repositorio (chart y `env-to-values.sh`).
2. Ajusta en cada archivo las URL de tus servidores (`TOMCAT_URL`, `WILDFLY_MANAGEMENT`, `WILDFLY_URL`, `WEBLOGIC_URL`, `WEBLOGIC_TARGET`) y, para Kubernetes, `REGISTRY`, `PULL_SECRET`, `K8S_NAMESPACE`, `K8S_SERVICE_TYPE`, `K8S_PORT` y `K8S_HEALTH_URL`.
3. En **Settings → CI/CD → Variables**, crea las credenciales que uses:

   | Variable | Para | Usuario |
   |---|---|---|
   | `TOMCAT_USER`, `TOMCAT_PASSWORD` | Tomcat | Con el rol `manager-script` en `tomcat-users.xml` |
   | `WILDFLY_USER`, `WILDFLY_PASSWORD` | WildFly | De administración (`add-user.sh`) |
   | `WEBLOGIC_USER`, `WEBLOGIC_PASSWORD` | WebLogic | Administrador del dominio |
   | `KUBECONFIG_FILE` (tipo **File**) | Kubernetes | kubeconfig de una cuenta con permiso para desplegar en el namespace |
   | `REGISTRY_USER`, `REGISTRY_PASSWORD` | Kubernetes | Usuario con permiso de subida en tu registro de imágenes |

   Márcalas como *Masked* cuando GitLab lo permita (valores de 8 caracteres o más).
4. En **Settings → CI/CD → Pipeline trigger tokens**, crea un token. Es el que registrarás en Generate Service.

## Registrar el pipeline en Generate Service

En **Configuraciones → CI/CD**, una integración por destino:

| Campo | Valor |
|---|---|
| Application server | `EMBEDDED` (Docker y Kubernetes), `TOMCAT`, `WILDFLY` o `WEBLOGIC` |
| HTTP method | `POST` |
| Pipeline URL | `https://<tu-gitlab>/api/v4/projects/<id del proyecto>/trigger/pipeline` |
| Authentication | Sin autenticación (el token del trigger va como parámetro) |
| How parameters are sent | **Formulario (form-data)** |
| Webhook | Sin webhook si Generate Service llega a tu GitLab por HTTPS con dominio; si tu GitLab es interno, usa el cliente local |

Parámetros, en este orden:

| Nombre | Valor |
|---|---|
| `variables[PROJECT]` | Primera fila: su valor lo pone Generate Service |
| `token` | El token del trigger |
| `ref` | La rama, por ejemplo `main` |
| `variables[TARGET]` | `docker`, `tomcat`, `wildfly`, `weblogic` o `kubernetes` |

Opcionales para Docker: `variables[DOCKER_PORT]` (puerto publicado, `8080` por defecto). Para Kubernetes: `variables[K8S_NAMESPACE]`, `variables[K8S_SERVICE_TYPE]`, `variables[K8S_PORT]` y `variables[K8S_HEALTH_URL]`. En los dos, `variables[ARTEFACT]` (`BINARY` por defecto; `SRC` compila con Maven en un contenedor).

## Notas

- **Lo que queda después del pipeline:** la carpeta de trabajo se borra al terminar. En Docker quedan la imagen y el contenedor en el servidor del runner (proyecto de compose con el nombre del proyecto en minúsculas: `docker compose -p <nombre> down` lo retira). En los servidores de aplicaciones queda la aplicación desplegada. En Kubernetes quedan el *release* de Helm (`helm uninstall <nombre> -n <namespace>` lo retira) y la imagen en tu registro.
- **YAML:** las líneas de `script` con `{ … }` o con `: ` dentro de comillas van en bloque literal (`- |`); si no, GitLab las interpreta como mapas o alias.
- **WebLogic:** la API REST de administración viene activa desde la versión 12.2.1. Si tu dominio la tiene apagada: *Domain → Configuration → General → Advanced → Enable RESTful Management Services*. Con tipos objeto de Oracle, el datasource debe tener desmarcado *Wrap Data Types*.
- **Kubernetes:** el chart de ejemplo pasa todas las variables del `.env` en claro al contenedor; en un ambiente real guarda las contraseñas en un Secret o en tu gestor de secretos.
