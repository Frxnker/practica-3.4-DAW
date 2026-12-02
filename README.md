# Actividad 3.4 · «Dockerizar» una web estática y publicarla en Docker Hub

**Implantación de Aplicaciones Web · 2º DAW · Curso 2026/2027**
**Alumno:** Francisco López Lobanova · GitHub: [Frxnker](https://github.com/Frxnker)

**Repositorio:** [https://github.com/Frxnker/practica-3.4-DAW](https://github.com/Frxnker/practica-3.4-DAW)
**Imagen en Docker Hub:** [https://hub.docker.com/r/frxnker/nginx-2048](https://hub.docker.com/r/frxnker/nginx-2048)

En esta práctica se crea un **Dockerfile** que genera una imagen con **Nginx** y la aplicación web estática **2048**. La imagen se publica en **Docker Hub**, primero a mano y después de forma automática con **GitHub Actions**. Por último, se despliega en una instancia EC2 de AWS con **Docker Compose**.

---

## Índice

- [Actividad 3.4 · «Dockerizar» una web estática y publicarla en Docker Hub](#actividad-34--dockerizar-una-web-estática-y-publicarla-en-docker-hub)
  - [Índice](#índice)
  - [1. Estructura del repositorio](#1-estructura-del-repositorio)
  - [2. Instancia EC2 y Docker](#2-instancia-ec2-y-docker)
  - [3. El Dockerfile](#3-el-dockerfile)
  - [4. Construcción y prueba de la imagen](#4-construcción-y-prueba-de-la-imagen)
  - [5. Publicación manual en Docker Hub](#5-publicación-manual-en-docker-hub)
    - [5.1. Etiquetado](#51-etiquetado)
    - [5.2. Inicio de sesión](#52-inicio-de-sesión)
    - [5.3. Publicación](#53-publicación)
  - [6. Publicación automática con GitHub Actions](#6-publicación-automática-con-github-actions)
    - [6.1. Secrets](#61-secrets)
    - [6.2. El workflow](#62-el-workflow)
    - [6.3. Problema: credenciales incorrectas](#63-problema-credenciales-incorrectas)
    - [6.4. Ejecución correcta](#64-ejecución-correcta)
  - [7. Despliegue con Docker Compose](#7-despliegue-con-docker-compose)
    - [7.1. compose.yaml](#71-composeyaml)
    - [7.2. Despliegue](#72-despliegue)
    - [7.3. Comprobación](#73-comprobación)
  - [Referencias](#referencias)

---

## 1. Estructura del repositorio

```
.
├── README.md
├── Dockerfile
├── compose.yaml
└── .github
    └── workflows
        └── publish-to-docker-hub.yml
```

| Archivo | Función |
|---|---|
| `Dockerfile` | Instrucciones para construir la imagen con Nginx y el 2048 |
| `.github/workflows/publish-to-docker-hub.yml` | Workflow de GitHub Actions que construye y publica la imagen en cada push |
| `compose.yaml` | Despliega la imagen publicada en la máquina virtual |

---

## 2. Instancia EC2 y Docker

Se usa una instancia EC2 con Ubuntu Server y los puertos 22 (SSH) y 80 (HTTP) abiertos en el grupo de seguridad, con la IP elástica `52.70.117.247`.

![Instancia en ejecución](img/02-instancia.png)

Docker y Docker Compose se instalan desde los repositorios de Ubuntu:

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2 docker-buildx
sudo systemctl enable --now docker
sudo usermod -aG docker ubuntu
```

| Comando | Función |
|---|---|
| `apt install docker.io docker-compose-v2 docker-buildx` | Instala Docker, el plugin `docker compose` y BuildKit |
| `systemctl enable --now docker` | Arranca Docker y hace que se inicie con el sistema |
| `usermod -aG docker ubuntu` | Permite usar Docker sin `sudo`. Se aplica al volver a iniciar sesión |

---

## 3. El Dockerfile

```dockerfile
FROM nginx:1.31.10

RUN apt-get update

RUN apt-get install -y curl && apt-get install -y git && \
    apt-get clean && rm -rf /var/lib/apt/lists/*

RUN git clone https://github.com/josejuansanchez/2048.git && mv 2048 /usr/share/nginx/html

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
```

![Dockerfile](img/01-dockerfile.png)

| Instrucción | Qué hace |
|---|---|
| `FROM nginx:1.31.10` | Parte de la imagen oficial de Nginx, con una versión concreta para que el resultado sea siempre el mismo. Ya trae el servidor instalado y configurado |
| `RUN apt-get update` | Actualiza la lista de paquetes |
| `RUN apt-get install -y curl git ...` | Instala `curl` y `git`. Después limpia la caché de `apt` (`apt-get clean` y `rm -rf /var/lib/apt/lists/*`) para que la imagen ocupe menos |
| `RUN git clone ... && mv 2048 /usr/share/nginx/html` | Clona el repositorio del juego y mueve la carpeta `2048` dentro de `/usr/share/nginx/html`, el directorio que sirve Nginx en esta imagen |
| `EXPOSE 80` | Indica que el contenedor escucha en el puerto 80 |
| `CMD ["nginx", "-g", "daemon off;"]` | Arranca Nginx en **primer plano**. Un contenedor vive mientras su proceso principal está en marcha: si Nginx pasara a segundo plano, el contenedor se pararía al instante |

Como la carpeta `/usr/share/nginx/html` ya existe, `mv` mete la carpeta `2048` dentro de ella. Por eso el juego se sirve en la ruta **`/2048/`**, y en la raíz queda la página de bienvenida de Nginx.

---

## 4. Construcción y prueba de la imagen

```bash
git clone https://github.com/Frxnker/practica-3.4-DAW.git
cd practica-3.4-DAW
docker build -t nginx-2048 .
docker images
```

`docker build` lee el `Dockerfile` de la carpeta actual (`.`) y crea la imagen con el nombre `nginx-2048` (`-t`).

![docker build](img/03-docker-build.png)

![docker images](img/04-docker-images.png)

Se prueba lanzando un contenedor temporal:

```bash
docker run -d --name prueba-2048 -p 80:80 nginx-2048
```

| Opción | Significado |
|---|---|
| `-d` | Ejecuta el contenedor en segundo plano |
| `--name prueba-2048` | Nombre del contenedor |
| `-p 80:80` | Publica el puerto 80 del contenedor en el puerto 80 de la máquina |

El juego se ve en `http://52.70.117.247/2048/`:

![Juego en el contenedor de prueba](img/05-juego-local.png)

Después se borra el contenedor de prueba para dejar libre el puerto 80:

```bash
docker rm -f prueba-2048
```

---

## 5. Publicación manual en Docker Hub

### 5.1. Etiquetado

Para publicar una imagen en Docker Hub, su nombre tiene que empezar por el usuario de Docker Hub. Se le asignan dos etiquetas: `1.0` (versión concreta) y `latest` (la versión más reciente):

```bash
docker tag nginx-2048 frxnker/nginx-2048:1.0
docker tag nginx-2048 frxnker/nginx-2048:latest
docker images
```

`docker tag` no copia la imagen: crea otro nombre que apunta a la misma. Por eso las tres tienen el mismo ID.

![Imagen etiquetada](img/06-docker-tag.png)

### 5.2. Inicio de sesión

```bash
docker login
```

Se inicia sesión con el usuario `frxnker`. En lugar de la contraseña de la cuenta se usa un **token de acceso personal**, que se puede revocar en cualquier momento sin cambiar la contraseña.

![docker login](img/07-docker-login.png)

### 5.3. Publicación

```bash
docker push frxnker/nginx-2048:1.0
docker push frxnker/nginx-2048:latest
```

El primer `push` sube todas las capas de la imagen. El segundo termina casi al instante, porque las capas ya están en Docker Hub y solo se añade la etiqueta `latest`.

![docker push](img/08-docker-push.png)

La imagen queda publicada en Docker Hub con las dos etiquetas:

![Etiquetas en Docker Hub](img/09-dockerhub-tags.png)

---

## 6. Publicación automática con GitHub Actions

El objetivo es que la imagen se construya y se publique en Docker Hub automáticamente cada vez que se hace push al repositorio.

### 6.1. Secrets

El workflow necesita las credenciales de Docker Hub, pero no se pueden escribir en el código porque el repositorio es público. Se guardan como **secrets** del repositorio en **Settings → Secrets and variables → Actions**:

| Secret | Contenido |
|---|---|
| `DOCKERHUB_USERNAME` | Usuario de Docker Hub |
| `DOCKERHUB_TOKEN` | Token de acceso con permisos **Read & Write**, creado en Docker Hub en **Account settings → Personal access tokens** |

GitHub cifra los secrets, no deja ver su valor una vez guardados y los oculta con `***` en los registros del workflow.

![Secrets del repositorio](img/10-secrets.png)

### 6.2. El workflow

Archivo `.github/workflows/publish-to-docker-hub.yml`:

```yaml
name: Publish image to Docker Hub

on:
  push:
    branches: [ "main" ]
  workflow_dispatch:

env:
  IMAGE_NAME: nginx-2048
  IMAGE_TAG: "1.0"

jobs:
  build:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Log into Docker Hub
        uses: docker/login-action@v3
        with:
          username: ${{ secrets.DOCKERHUB_USERNAME }}
          password: ${{ secrets.DOCKERHUB_TOKEN }}

      - name: Build and push Docker image
        uses: docker/build-push-action@v6
        with:
          context: .
          push: true
          tags: |
            ${{ secrets.DOCKERHUB_USERNAME }}/${{ env.IMAGE_NAME }}:${{ env.IMAGE_TAG }}
            ${{ secrets.DOCKERHUB_USERNAME }}/${{ env.IMAGE_NAME }}:latest
```

| Parte | Qué hace |
|---|---|
| `on: push: branches: [ "main" ]` | El workflow se ejecuta en cada push a la rama `main` |
| `workflow_dispatch` | Permite lanzarlo a mano desde la pestaña **Actions** |
| `env` | Nombre y etiqueta de la imagen, definidos en un solo sitio |
| `runs-on: ubuntu-latest` | Se ejecuta en una máquina virtual de GitHub con Ubuntu |
| `actions/checkout` | Descarga el código del repositorio en esa máquina |
| `docker/setup-buildx-action` | Prepara BuildKit para construir la imagen |
| `docker/login-action` | Inicia sesión en Docker Hub con los secrets |
| `docker/build-push-action` | Construye la imagen con el `Dockerfile` y publica las etiquetas `1.0` y `latest` |

### 6.3. Problema: credenciales incorrectas

El workflow falló en el paso de inicio de sesión:

```
Error response from daemon: Get "https://registry-1.docker.io/v2/": unauthorized: incorrect username or password
```

![Workflow fallido](img/11-workflow-error.png)

El workflow se había lanzado antes de crear los secrets y, después, el token guardado no era válido. Se solucionó creando un **token nuevo** en Docker Hub, específico para GitHub Actions y con permisos *Read & Write*, actualizando los dos secrets y volviendo a ejecutar el workflow con **Re-run jobs**.

### 6.4. Ejecución correcta

![Workflow correcto](img/12-workflow-ok.png)

![Pasos del workflow](img/13-workflow-pasos.png)

Desde ese momento, cada push a `main` publica automáticamente una imagen nueva en Docker Hub, sin ejecutar ningún comando a mano.

---

## 7. Despliegue con Docker Compose

### 7.1. compose.yaml

```yaml
services:
  web:
    image: frxnker/nginx-2048:1.0
    ports:
      - 80:80
    restart: always
```

| Línea | Requisito del enunciado |
|---|---|
| `image: frxnker/nginx-2048:1.0` | Usa la imagen publicada en Docker Hub, con el usuario y una etiqueta concreta. No se usa la opción `build` |
| `ports: - 80:80` | Mapea el puerto 80 del contenedor al puerto 80 de la máquina virtual |
| `restart: always` | Reinicia el contenedor si se detiene de forma inesperada, y también cuando se reinicia la instancia |

Se usa la etiqueta `1.0` y no `latest` para que el despliegue sea siempre el mismo. Con `latest`, cualquier push al repositorio cambiaría la imagen que se despliega.

### 7.2. Despliegue

Para comprobar que la imagen se descarga de Docker Hub, primero se borran las imágenes construidas en local:

```bash
docker rmi frxnker/nginx-2048:1.0 frxnker/nginx-2048:latest nginx-2048:latest
docker compose up -d
docker compose ps
```

`docker compose up -d` descarga la imagen de Docker Hub (*Pulling*) y crea el contenedor en segundo plano:

![docker compose up](img/14-compose-up.png)

![docker compose ps](img/15-compose-ps.png)

### 7.3. Comprobación

El juego está disponible en **[http://52.70.117.247/2048/](http://52.70.117.247/2048/)**:

![Juego desplegado con Docker Compose](img/16-juego-compose.png)

---

## Referencias

- [Enunciado de la práctica](https://josejuansanchez.org/iaw/practica-dockerizar-web/index.html)
- [Aplicación 2048](https://github.com/josejuansanchez/2048)
- [Ejemplo de GitHub Actions del profesor](https://github.com/josejuansanchez/2048-github-actions)
- [Referencia del Dockerfile](https://docs.docker.com/reference/dockerfile/)
- [Referencia del archivo Compose](https://docs.docker.com/reference/compose-file/)
- [Publicación de imágenes de Docker con GitHub Actions](https://docs.github.com/es/actions/use-cases-and-examples/publishing-packages/publishing-docker-images)