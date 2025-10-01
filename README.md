# Symfony + PHP 8.3 + NGINX Boilerplate

Lightweight Dockerized boilerplate for Symfony apps running on PHP 8.3 FPM with NGINX
and a simple supervisord init to run nginx + php-fpm in a single container. Intended
as a starting point for local development or small deployments behind a reverse proxy.

## Features

- PHP 8.3 (FPM) base image
- NGINX bundled inside the same container (managed by supervisord)
- Optional Node.js installation at build time
- Common PHP extensions preinstalled: gd, intl, opcache, pdo_mysql, pdo_pgsql, sockets, zip
- PECL extensions: apcu, redis, amqp (best-effort install)
- Composer binary copied from official Composer image
- Preconfigured php.ini tweaks (timezone, memory limits, upload limits)
- NGINX config that serves Symfony's `public/` directory and routes to index.php
- Docker Compose skeleton to build the image and mount project sources

## Quickstart

Prerequisites: Docker and Docker Compose installed.

1. Clone your Symfony application into this repository root, or place your project files
	 so that `public/` is available at the repository root.

2. Build and start the container (from the repository root):

```bash
docker compose up --build -d
```

This repository's `docker-compose.yaml` defines a single `php` service that builds the
image from the provided `Dockerfile` and mounts the current directory to `/var/www`.

3. Visit your application in the browser. The container exposes port 80 from inside the
	 container; if you're using a reverse proxy or an additional nginx container, configure
	 it to forward requests to the container. By default the image exposes port 80 but
	 the compose file does not publish it to the host — this is left for the user to
	 configure (see "Publishing ports" below).

4. To run commands inside the container (artisan/console/composer/etc):

```bash
docker compose run --rm php bash
# or
docker compose exec php bash
```

If your compose service is named differently, replace `php` with the service name.

## Important files and layout

- `Dockerfile` - builds a PHP 8.3 FPM image with NGINX and supervisord. Node.js can be
	optionally installed at build-time by setting `ARG INSTALL_NODE=1`.
- `docker-compose.yaml` - simple compose file that builds the `php` service from the
	`Dockerfile` and mounts the project into `/var/www`.
- `docker/configs/etc/nginx/nginx.conf` - main nginx configuration (runs in foreground)
- `docker/configs/etc/nginx/conf.d/default.conf` - server block that serves `public/`
	and forwards PHP requests to fastcgi on 127.0.0.1:9000 (php-fpm from same container)
- `docker/configs/etc/php-fpm.d/default.conf` - basic php-fpm pool config snippet
- `docker/configs/etc/supervisord.conf` - supervisord config that starts `nginx` and
	`php-fpm` in the container
- `docker/configs/php-ini/redis.ini.dist` - sample php.ini extension config for phpredis

## Notes on design and customization

- Single-container approach: nginx and php-fpm run in the same container under
	supervisord. This is convenient for local development but for production you may
	prefer separate containers (one for php-fpm, one for nginx) for scaling and security.

- Port publishing: `docker-compose.yaml` in this boilerplate does not publish container
	port 80 to the host. To access the app from your host machine you can either:

	- Publish the port by adding to the `php` service:

		ports:
			- "8080:80"

	- Or place this container behind a reverse proxy (nginx, Traefik, Caddy) on the host
		or in another container and forward traffic to the container's internal port 80.

- FastCGI: `default.conf` uses `fastcgi_pass 127.0.0.1:9000;` because php-fpm runs in
	the same container. If you separate php-fpm to another container, change this to the
	php-fpm container name and published port or a unix socket mount.

- Node.js: The Dockerfile accepts an ARG `INSTALL_NODE` (default 1) and installs Node.js
	LTS 20 during build. To disable Node installation pass `--build-arg INSTALL_NODE=0`
	when building.

- Composer: the Composer binary is copied from the official Composer image into the
	final image as `/usr/bin/composer`.

## Example: Build with Node disabled

```bash
docker compose build --build-arg INSTALL_NODE=0
docker compose up -d
```

## Troubleshooting

- Logs: supervisord is configured to run in the foreground and route nginx/php-fpm
	stdout/stderr to container logs. Use:

```bash
docker compose logs -f
```

- If you get permission or ownership issues when writing cache or logs, check that the
	project files mounted into `/var/www` have the correct permissions for the
	`www-data` user (the container runs processes as `www-data` by default during build
	and files are served as that user). For local development it's common to `chown`
	folders or set permissive write permissions on `var/` and `vendor/`.

## Security considerations

- This image is tailored for development. Before using in production:
	- Consider running nginx and php-fpm in separate containers.
	- Drop root privileges where appropriate and run long-running services as non-root.
	- Review installed packages and remove build-time-only dependencies.
	- Lock down published ports and configure TLS at the reverse proxy layer.
