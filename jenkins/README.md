# Jenkins

Pipelines declarativos de ejemplo para desplegar una API generada con Generate Service.

| Archivo | Destino | Application server en Generate Service |
|---|---|---|
| [`docker.jenkinsfile`](docker.jenkinsfile) | Contenedor Docker en el servidor de Jenkins | `EMBEDDED` |
| [`kubernetes.jenkinsfile`](kubernetes.jenkinsfile) | Kubernetes con Helm (chart mínimo en [`kubernetes/`](../kubernetes/)) | `EMBEDDED` |
| [`tomcat.jenkinsfile`](tomcat.jenkinsfile) | Apache Tomcat (API del manager, `curl`) | `TOMCAT` |
| [`wildfly.jenkinsfile`](wildfly.jenkinsfile) | WildFly (API HTTP de administración, `curl`) | `WILDFLY` |
| [`weblogic.jenkinsfile`](weblogic.jenkinsfile) | Oracle WebLogic (API REST de administración) | `WEBLOGIC` |

## Requisitos

- Jenkins con los plugins **Pipeline** y **Credentials Binding**.
- Docker disponible para Jenkins (para ejecutar `lorenzolince/generate-devops`).
- Tomcat, WildFly y WebLogic: `curl` en el agente. Despliegan con la API de cada servidor, sin Maven ni plugins:
  - Tomcat: API del manager (`/manager/text/deploy`), usuario con el rol `manager-script`.
  - WildFly: API HTTP de administración (puerto 9990, autenticación digest), usuario de `add-user.sh`.
  - WebLogic: API REST de administración (`/management/weblogic/latest`, activa desde 12.2.1); si tu dominio la tiene apagada: *Domain → Configuration → General → Advanced → Enable RESTful Management Services*.
- Kubernetes: `helm` y `kubectl` en el agente y un registro de imágenes al que Jenkins pueda subir y del que el clúster pueda descargar.

## Crear el job

1. **New Item → Pipeline** y pega el contenido del Jenkinsfile (o apúntalo desde tu repositorio).
2. En **Build Triggers** marca **Trigger builds remotely** y escribe un token, por ejemplo `mi-token-secreto`.
3. Ajusta el bloque `environment` del Jenkinsfile (hosts, puertos, registro, rutas).
4. Crea las credenciales que use el ejemplo (tabla siguiente).
5. Ejecuta el job una vez a mano (puede fallar por no recibir `project`): así Jenkins registra los parámetros.

| Credencial (ID) | Tipo | Ejemplo |
|---|---|---|
| `tomcat-credentials` | Username with password | Usuario con el rol `manager-script` del Tomcat Manager |
| `wildfly-credentials` | Username with password | Usuario de gestión creado con `add-user.sh` |
| `weblogic-credentials` | Username with password | Usuario administrador del dominio |
| `k8s-kubeconfig` | Secret file | kubeconfig con permisos para desplegar en el namespace |

## Registrar en Generate Service

| Campo | Valor |
|---|---|
| HTTP method | `GET` |
| Pipeline URL | `https://jenkins.example.com/job/<job>/buildWithParameters` |
| Authentication | Basic, con un usuario de Jenkins con permiso *Job/Build* |
| How parameters are sent | En la URL (query parameters) |
| Parameters | `project` = `default` (lo reemplaza Generate Service), `token` = el token del paso 2 y los propios del ejemplo |

Parámetros propios de cada ejemplo:

| Ejemplo | Parámetro | Por defecto | Descripción |
|---|---|---|---|
| Docker | `DOCKER_PORT` | `8080` | Puerto publicado en el host |
| Docker | `ARTEFACT` | `BINARY` | `SRC` compila en Jenkins con Maven |
| Kubernetes | `K8S_PORT` | `80` | Puerto del Service |
| Todos | `projectName` | vacío | Carpeta del proyecto; si falta, se toma la que dejó generate-devops |

Notas de Jenkins:

- Con el **token del job** en la URL, Jenkins acepta `GET` y no pide el *crumb* CSRF. Sin token, solo acepta `POST`, y con usuario y contraseña te pedirá el *crumb* (con un API token de usuario no lo pide).
- Jenkins no distingue mayúsculas en las variables de entorno: un parámetro `project` y una variable `PROJECT` son la misma. Por eso los ejemplos leen `$project` en el shell y calculan los nombres derivados en Groovy.

## Jenkins en un contenedor

Si Jenkins corre en Docker y usa el Docker del host (socket montado), la carpeta que se monta en generate-devops debe ser la **ruta en el host**, no la del contenedor. Cambia `HOST_WORKSPACE` en el Jenkinsfile:

```groovy
HOST_WORKSPACE = "/srv/jenkins_home/workspace/${env.JOB_NAME}"
```

## Kubernetes

1. Copia la carpeta [`kubernetes/`](../kubernetes/) a una ruta del servidor de Jenkins y ponla en `K8S_FILES`.
2. Haz `docker login` en Jenkins contra tu registro y ponlo en `REGISTRY`.
3. Si el registro pide autenticación para descargar, crea el secret en el namespace y agrega `--set imagePullSecret=<nombre>` al `helm upgrade`:

   ```sh
   kubectl -n <namespace> create secret docker-registry registry-pull \
     --docker-server=registry.example.com --docker-username=<usuario> --docker-password=<contraseña>
   ```

4. Si el registro usa un certificado de una CA propia, el clúster debe confiar en esa CA.

El chart es un ejemplo mínimo: un **Deployment** y un **Service** (`ClusterIP`, `NodePort` o `LoadBalancer`). `env-to-values.sh` convierte el `.env` del proyecto en variables de entorno del contenedor, todas en claro. Para producción, agrega lo que necesites: Secret para las contraseñas, Ingress, sondas de salud (`/actuator/health/liveness` y `/actuator/health/readiness`), réplicas y recursos.
