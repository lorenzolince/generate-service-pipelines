# Kubernetes

Archivos comunes para desplegar una API generada en Kubernetes con Helm. Los usa cualquier pipeline de este repositorio ([`jenkins/kubernetes.jenkinsfile`](../jenkins/kubernetes.jenkinsfile) y [`gitlab/pipelines/kubernetes.yml`](../gitlab/pipelines/kubernetes.yml)).

| Archivo | Qué es |
|---|---|
| [`chart/`](chart/) | Chart mínimo: un **Deployment** y un **Service**. Nada más: sin Secret, Ingress ni sondas |
| [`env-to-values.sh`](env-to-values.sh) | Convierte el `.env` del proyecto generado en la clave `env` del chart |

## Uso

```sh
./env-to-values.sh <carpeta del proyecto>/.env > k8s-values.yaml

helm upgrade --install my-api ./chart \
  --namespace default \
  -f k8s-values.yaml \
  --set image.repository=registry.example.com/my-api \
  --set-string image.tag=1 \
  --set service.type=LoadBalancer \
  --set service.port=80 \
  --wait
```

| Valor | Por defecto | Descripción |
|---|---|---|
| `image.repository` / `image.tag` | `registry.example.com/my-api` / `latest` | Imagen construida con el `Dockerfile` del proyecto |
| `imagePullSecret` | vacío | Secret `docker-registry` del namespace, si el registro pide autenticación |
| `containerPort` | `8080` | Puerto de la API dentro del contenedor |
| `service.type` / `service.port` | `ClusterIP` / `80` | Tipo y puerto del Service |
| `env` | `{}` | Variables de entorno (las arma `env-to-values.sh`) |
| `resources` | 100m / 512Mi (pedido), 1Gi (límite) | CPU y memoria |

Las variables van en claro para que el ejemplo sea fácil de seguir. Para producción, guarda las contraseñas en un Secret o en el gestor de secretos de tu plataforma y agrega lo que necesites: Ingress, sondas (`/actuator/health/liveness` y `/actuator/health/readiness`), réplicas y recursos.
