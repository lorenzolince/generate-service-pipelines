# Generate Service Pipelines

Pipelines de ejemplo para desplegar automáticamente las APIs que genera [**Generate Service**](https://generate-service.com/) con la entrega **CI/CD**. Cada carpeta corresponde a un proveedor de integración continua. Los ejemplos se pueden copiar y adaptar a la infraestructura propia.

Generate Service genera el microservicio y dispara tu pipeline; el pipeline descarga el proyecto, lo compila si hace falta y lo despliega donde tú decidas: Docker, Tomcat, WildFly, WebLogic o Kubernetes.

## Proveedores

| Carpeta | Proveedor | Estado |
|---|---|---|
| [`jenkins/`](jenkins/) | Jenkins (pipeline declarativo) | Disponible: Docker, Tomcat, WildFly, WebLogic y Kubernetes |
| [`gitlab/`](gitlab/) | GitLab CI/CD (trigger API) | Disponible: Docker, Tomcat, WildFly, WebLogic y Kubernetes |
| [`github/`](github/) | GitHub Actions (`repository_dispatch`) | Disponible: Docker, Tomcat, WildFly, WebLogic y Kubernetes |
| [`azure-devops/`](azure-devops/) | Azure Pipelines (REST runs API) | Disponible: Docker, Tomcat, WildFly, WebLogic y Kubernetes |
| [`bitbucket/`](bitbucket/) | Bitbucket Pipelines (REST API) | Disponible: Docker, Tomcat, WildFly, WebLogic y Kubernetes |

Archivos comunes a todos los proveedores:

| Carpeta | Contenido |
|---|---|
| [`kubernetes/`](kubernetes/) | Chart mínimo de Helm (Deployment + Service) y `env-to-values.sh` para desplegar en Kubernetes |

Cualquier otro proveedor sirve si cumple lo que describe [Qué debe hacer un pipeline](#qué-debe-hacer-un-pipeline).

## En acción

Los cinco destinos (Docker, Tomcat, WildFly, WebLogic y Kubernetes) desplegados con cada proveedor:

| Jenkins | GitLab CI/CD |
|---|---|
| [![Jenkins](docs/img/jenkins.png)](docs/img/jenkins.png) | [![GitLab](docs/img/gitlab.png)](docs/img/gitlab.png) |

| GitHub Actions | Azure Pipelines |
|---|---|
| [![GitHub Actions](docs/img/github-actions.png)](docs/img/github-actions.png) | [![Azure DevOps](docs/img/azure-devops.png)](docs/img/azure-devops.png) |

| Bitbucket Pipelines | |
|---|---|
| [![Bitbucket](docs/img/bitbucket.png)](docs/img/bitbucket.png) | |

## Cómo funciona

```
Generate Service ──(1) dispara la URL de tu pipeline con el parámetro "project"──▶ Pipeline
Pipeline ──(2) docker run lorenzolince/generate-devops (PROJECT=<project>)──▶ descarga el proyecto generado
Pipeline ──(3) compila / construye la imagen / despliega──▶ Docker, servidor de aplicaciones o Kubernetes
```

1. Al generar con la entrega **CI/CD**, Generate Service llama a la URL de tu pipeline con los parámetros que registraste.
2. El **primer parámetro** siempre lleva el proyecto generado y no se puede borrar: ponle el nombre que espera tu pipeline (`project` en Jenkins, `variables[PROJECT]` en GitLab); su valor lo pone Generate Service al disparar el pipeline. Los demás parámetros se envían tal cual (por ejemplo, el token de tu job o del trigger). En proveedores que esperan el cuerpo **anidado** (GitHub Actions con `repository_dispatch`, Azure DevOps, Bitbucket), en vez del primer parámetro se usa una **plantilla JSON** con el marcador `{{PROJECT}}` donde va el proyecto; ver [`github/`](github/), [`azure-devops/`](azure-devops/) y [`bitbucket/`](bitbucket/).
3. El pipeline ejecuta la imagen pública [`lorenzolince/generate-devops`](https://hub.docker.com/r/lorenzolince/generate-devops) con ese valor. La imagen descarga el proyecto, lo compila y lo deja en la carpeta montada en `/app/data`.
4. El resto del pipeline es tuyo: construir la imagen, publicar el WAR, desplegar con Helm, ejecutar pruebas, etc.

### Quién dispara el pipeline

- **Sin webhook:** el servidor de Generate Service llama directamente a la URL del pipeline. La URL debe ser pública y usar **HTTPS con un nombre de dominio**.
- **Con webhook (cliente local):** si tu CI está en una red privada, el [cliente local](https://lincetechnology.net/generate-service/guia/cliente-local/) de tu red recibe el aviso desde tu navegador y es quien llama al pipeline. Así la URL puede ser interna (por ejemplo `http://192.168.1.20:8080/...`).

## Registrar el pipeline en Generate Service

En **Configuraciones → CI/CD** (*Continuous integration*):

| Campo | Qué poner |
|---|---|
| Integration name | Nombre con el que lo eliges al generar, por ejemplo `JENKINS_DOCKER` |
| Application server | `EMBEDDED` (jar autónomo: Docker, Kubernetes), `TOMCAT`, `WILDFLY` o `WEBLOGIC`. La integración solo se ofrece para proyectos con ese servidor |
| HTTP method | El que acepte tu CI. Jenkins con token de job: `GET`. GitLab (trigger API): `POST` |
| Pipeline URL | URL que dispara el pipeline, por ejemplo `https://jenkins.example.com/job/deployment-docker/buildWithParameters` o `https://gitlab.example.com/api/v4/projects/<id>/trigger/pipeline` |
| Authentication | Sin autenticación, usuario y contraseña (Basic) o token, según tu CI |
| How parameters are sent | En la URL (query), formulario o JSON. GitLab: formulario (form-data) |
| Parameters | Primero el del proyecto (`project` o `variables[PROJECT]`), luego los que pida tu pipeline (`token`, `ref`, `DOCKER_PORT`, …) |
| Webhook | Opcional, ver [Quién dispara el pipeline](#quién-dispara-el-pipeline) |

Al generar, elige la entrega **CI/CD** (o **CI/CD + prueba**, **CI/CD + código**) y la integración registrada.

## Qué debe hacer un pipeline

1. Recibir el parámetro del proyecto (en los ejemplos, `project`).
2. Ejecutar generate-devops montando una carpeta de trabajo en `/app/data`:

   ```sh
   docker run --rm -v "<carpeta de trabajo>":/app/data -e "PROJECT=<valor de project>" lorenzolince/generate-devops:latest
   ```

3. Usar la carpeta que queda en `/app/data/<NombreDelProyecto>`: trae el `.env` con las variables del microservicio, el `Dockerfile`, `docker-compose.yml`, `runDocker.sh` y el artefacto en `target/` (jar o war).

Variables de generate-devops:

| Variable | Obligatoria | Descripción |
|---|---|---|
| `PROJECT` | Sí | El valor del parámetro `project` que envía Generate Service |

Montar `-v <carpeta>:/app/.m2` es opcional y permite reutilizar la caché de Maven entre ejecuciones.

## Seguridad

- El valor de `project` funciona como una credencial temporal para descargar tu proyecto: no lo imprimas en los logs ni lo guardes.
- Las contraseñas de tus servidores, registros y clústeres van en el gestor de credenciales de tu CI, nunca escritas en el pipeline.
- El `.env` generado contiene los datos de conexión de tu base de datos. Los ejemplos los pasan al contenedor tal cual para que sean fáciles de seguir; en producción guárdalos en el gestor de secretos de tu plataforma (por ejemplo, un Secret de Kubernetes).

## Soporte

- [Guía de Generate Service: CI/CD](https://lincetechnology.net/generate-service/guia/ci-cd/)
- [Generate Service Test](https://github.com/lorenzolince/generate-service-test): bases de datos y esquemas de prueba.
- [**Lince Technology**](https://lincetechnology.net/) desarrolla Generate Service y puede apoyar con la integración de tus pipelines.
