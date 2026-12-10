# evaluacion-hola

Microservicio `ms-hola` del proyecto final. `GET /hola` llama al otro
microservicio y devuelve su respuesta (`chao`). `GET /live` devuelve `ok`
sin depender de chao.

`CHAO_URL` se lee del entorno. En OpenShift procede del ConfigMap:
`http://evaluacion-chao:8000/chao`. No se fija la URL en el codigo Python.
Si falta la variable, `/hola` responde 500; si chao no esta disponible,
responde 502 y registra el error.

## Prueba en Windows

Con Python 3.12 instalado, desde esta carpeta:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m unittest discover
$env:CHAO_URL = "http://localhost:8001/chao"
.\.venv\Scripts\python.exe main.py
```

Para comprobar `/hola`, chao debe estar escuchando en el puerto local 8001.
En otra terminal:

```powershell
curl.exe --fail http://localhost:8000/live
curl.exe --fail http://localhost:8000/hola
```

Con un motor Docker disponible, desde la carpeta que contiene ambos repos:

```powershell
docker build -t evaluacion-chao:local .\evaluacion-chao
docker build -t evaluacion-hola:local .\evaluacion-hola
docker network create proyecto-final-local
docker run -d --name pf-chao --network proyecto-final-local --user 1001230000:0 -p 8001:8000 evaluacion-chao:local
docker run -d --name pf-hola --network proyecto-final-local --user 1001230000:0 -e CHAO_URL=http://pf-chao:8000/chao -p 8000:8000 evaluacion-hola:local
curl.exe --fail http://localhost:8001/chao
curl.exe --fail http://localhost:8000/live
curl.exe --fail http://localhost:8000/hola
```

Las respuestas esperadas son `chao`, `ok` y `chao`. Para finalizar
exclusivamente estos contenedores de prueba y su red:

```powershell
docker rm -f pf-hola pf-chao
docker network rm proyecto-final-local
```

Docker Desktop no es necesario para desplegar las imagenes publicadas.
El pipeline tambien comprueba los contenedores y la comunicacion real en
el runner de GitHub Actions; esto no sustituye la prueba local del documento.

## Manifiestos

- Deployment con solicitudes `50m` CPU / `64Mi` y limites `200m` / `128Mi`.
- Probes `/live` y ConfigMap inyectado mediante `envFrom`.
- Service ClusterIP en `8000`.
- HPA entre 1 y 3 replicas, CPU y memoria al 80%, como en el ejemplo de
  clase. El Deployment deja las replicas a cargo del HPA.
- Etiqueta `app.kubernetes.io/part-of: proyecto-final`.
- Route al Service con TLS `edge` y redireccion de HTTP a HTTPS.
- No se crea ningun namespace.

Los nombres existentes `evaluacion-hola` se mantienen coherentes entre el
repositorio, la imagen y los recursos. Este es el servicio llamado
`ms-hola` en el documento.

## Primer despliegue en la VM

Primero despliega evaluacion-chao. Con `oc login` ya realizado:

```bash
oc project galo-recalde-dev
git clone https://github.com/GaloRecalde4256/evaluacion-hola.git
cd evaluacion-hola
oc apply -f k8s/
oc rollout status deployment/evaluacion-hola --timeout=180s
oc exec deployment/evaluacion-hola -- python -c "import os; from urllib.request import urlopen; print(urlopen(os.environ['CHAO_URL'], timeout=5).read().decode())"
HOST=$(oc get route evaluacion-hola -o jsonpath='{.spec.host}')
curl --fail --show-error "https://${HOST}/hola"
```

La respuesta final debe ser `chao`. El host real lo asigna OpenShift; no
se inventa ni se configura un dominio adicional. La imagen inicial del
Deployment usa un SHA publicado; el pipeline selecciona el SHA nuevo.

Los archivos se editan y se suben desde Windows. En la VM solo se clona
o se hace `git pull --ff-only`; no se editan archivos versionados.

## CI/CD

Sigue la seccion **Credenciales de CI/CD** del
[README de chao](https://github.com/GaloRecalde4256/evaluacion-chao#credenciales-de-cicd-una-sola-vez-para-ambos-servicios)
para crear una unica ServiceAccount `github-deployer`, darle rol `edit`
y generar el Secret de tipo `kubernetes.io/service-account-token`.

En este repositorio tambien deben existir estos Repository secrets:

| Nombre | Valor |
| --- | --- |
| `DOCKERHUB_PAT` | Token Docker Hub con permisos Read & Write |
| `OPENSHIFT_SERVER` | URL de la API obtenida con `oc whoami --show-server` |
| `OPENSHIFT_NAMESPACE` | `galo-recalde-dev` |
| `OPENSHIFT_TOKEN` | Token de la ServiceAccount, no el temporal personal |

Nunca publiques ni compartas tokens.

`.github/workflows/ci-cd.yml` se ejecuta en push a `main` o manualmente:

1. `build`: tests unitarios, construccion y prueba de los dos contenedores
   con UID arbitrario. La prueba usa el SHA inicial publicado de chao y
   comprueba que `/hola` devuelve realmente su respuesta. Publica
   `galorecalde4256/evaluacion-hola:<SHA-del-commit>`.
2. `deploy` (`needs: build`): instala `oc`, inicia sesion con los secretos,
   aplica los manifiestos, cambia la imagen al SHA nuevo, espera el rollout
   y verifica `https://<host>/hola`.

Despues del primer despliegue, los cambios se despliegan automaticamente.
El workflow falla si faltan secretos, falla el rollout o la Route no
devuelve `chao`. Chao debe estar desplegado primero.

## Entrega

- [Guia practica de contenedores, Kubernetes y OpenShift (Word)](Guia-practica-contenedores-Kubernetes-OpenShift.docx).
- [Informe de evaluacion del proyecto (Word)](Informe-evaluacion.docx).
- Evidencias: [pipeline verde](evidencias/pipeline-hola.png),
  [tag SHA en Docker Hub](evidencias/dockerhub-hola.png),
  [pruebas Python locales](evidencias/pruebas-python-local.json) y
  [salida de tests unitarios](evidencias/tests-unitarios.txt).
- Docker en la VM por SSH: [registro real](evidencias/pruebas-docker-vm.txt)
  y [script reproducible](evidencias/validar-docker-vm.sh).
- Repositorio: https://github.com/GaloRecalde4256/evaluacion-hola
- Imagenes: https://hub.docker.com/r/galorecalde4256/evaluacion-hola/tags
- Pipeline: https://github.com/GaloRecalde4256/evaluacion-hola/actions
- URL HTTPS: https://evaluacion-hola-galo-recalde-dev.apps.rm2.thpm.p1.openshiftapps.com/hola
- Las capturas corresponden a una ejecucion exitosa identificada en el
  informe; un nuevo push genera otra imagen y otro despliegue.
- Obtener la URL real con:

```bash
oc get route evaluacion-hola -o jsonpath='https://{.spec.host}/hola'
```

Comprueba esa URL antes de entregarla. Tener manifiestos y pipelines no
equivale a haber verificado un despliegue real.

### Estado de las pruebas locales (10/12/2026)

Python 3.12.10: 4 tests de hola y 2 de chao aprobados; 6 comprobaciones
HTTP locales con cuerpo exacto y estado 200, incluida la comunicacion
hola -> chao. Chao se inicio en 8001 con Flask CLI para no modificar
el codigo: `python -m flask --app main run --host 127.0.0.1 --port 8001`.

Docker en la VM Linux por SSH: ambas imagenes construidas, contenedores
con UID `1001230000:0` y 6 comprobaciones HTTP aprobadas, incluida la
comunicacion por DNS interno. La limpieza termino con `EXIT_CODE=0`.
No se instalaron herramientas adicionales en Windows para esta alternativa.

Para reproducir en una VM con las herramientas existentes:

```bash
bash evidencias/validar-docker-vm.sh
```

El script usa `sudo docker`, puertos locales asignados automaticamente y
una red propia; limpia solo sus contenedores y red. Conserva imagenes,
clones y registro en el directorio que indica al terminar. Envia el contexto
de construccion mediante `tar` por stdin para evitar el acceso de Docker
a rutas temporales que no sean visibles para su cliente.
Se conservan finales de linea LF para ejecutar el script en Linux.

Esto NO demuestra Docker local en Windows. Falta confirmar con el docente
la aceptacion de esta alternativa y los nombres actuales de los repos.
