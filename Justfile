set dotenv-load

image := env("WEBSITE_IMAGE", "website:local")
container := env("WEBSITE_CONTAINER", "website-local")
host_port := env("WEBSITE_PORT", "8080")

default:
    @just --list

# Build the local Docker image
build:
    docker build --tag {{image}} .

# Build and start the website in Docker
run: build
    docker rm --force {{container}} 2>/dev/null || true
    docker run --detach --name {{container}} --publish 127.0.0.1:{{host_port}}:8080 {{image}}
    @echo "Website running at http://localhost:{{host_port}}"

# Follow container logs
logs:
    docker logs --follow {{container}}

# Stop and remove the local container
stop:
    docker rm --force {{container}} 2>/dev/null || true
