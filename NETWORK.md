# Network and package download troubleshooting

Start with the exact error. A Docker image pull failure and a pip package download failure are different problems.

## Images and registry

Run `docker compose pull` in the required tool directory before recording. Verify DNS, access and image tags. If the registry is inaccessible, use a trusted registry mirror approved for your environment. Do not disable TLS, replace tags blindly, or overwrite /etc/docker/daemon.json. Back up existing daemon settings, retain log rotation and address pools, and consult [Docker registry mirror documentation](https://docs.docker.com/docker-hub/image-library/mirror/). A mirror may not cache every registry or version.

## PyPI for the APM demo

The Python base image and its libraries are separate downloads. A connection timeout to pypi.org may yield “No matching distribution found” even when the pinned package exists.

```bash
curl -I --connect-timeout 10 https://pypi.org/simple/flask/
curl -I --connect-timeout 10 https://mirror-pypi.runflare.com/simple/flask/
```

The second URL is an optional mirror published by [Runflare](https://runflare.com/mirrors/pypi-mirror/). Verify availability and package provenance on your own network. Do not use an untrusted mirror or disable TLS verification.

```bash
cd /opt/observability-bootcamp/apm-demo
docker compose build --build-arg PIP_INDEX_URL=https://mirror-pypi.runflare.com/simple
docker compose up -d
```

The Dockerfile defaults to official PyPI; only the build argument changes the package source. If connectivity works on the VM but not during the build, check DNS, proxy settings and the build network. Use Docker's documented build.network setting only when necessary; keep the runtime observability network unchanged. If both endpoints fail, use an approved internal package proxy or a trusted prebuilt image/offline wheel workflow; do not change pinned versions to hide a connectivity error.
