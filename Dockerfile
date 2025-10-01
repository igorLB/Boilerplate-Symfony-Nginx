# dockerfile
FROM php:8.3-fpm-bookworm

# Build-time toggles: set to 1 to enable at build
ARG INSTALL_NODE=1

ENV TZ="America/Sao_Paulo"
ENV ACCEPT_EULA=Y
ENV NODE_MAJOR=20

# Basic packages, nginx, php build deps and runtime deps
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        nginx \
        gettext-base \
        ca-certificates \
        gnupg \
        curl \
        zlib1g-dev \
        g++ \
        git \
        libicu-dev \
        zip \
        libzip-dev \
        libpq-dev \
        sudo \
        wget \
        imagemagick \
        libfreetype6-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libwebp-dev \
        libxpm-dev \
        ghostscript \
        supervisor \
        librabbitmq-dev \
        openssh-client \
        unzip \
    ; \
    # php extensions build/configure/install
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp --with-xpm; \
    docker-php-ext-install -j"$(nproc)" gd intl opcache pdo pdo_mysql pgsql pdo_pgsql sockets zip; \
    pecl install apcu redis amqp || true; \
    docker-php-ext-enable apcu amqp redis || true; \
    # logs to stdout/stderr
    ln -sf /dev/stdout /var/log/nginx/access.log; \
    ln -sf /dev/stderr /var/log/nginx/error.log; \
    mkdir -p /docker-entrypoint.d; \
    apt-get clean; rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Optional: install Node.js (from NodeSource)
RUN if [ "${INSTALL_NODE}" = "1" ]; then \
        set -eux; \
        mkdir -p /etc/apt/keyrings; \
        curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg; \
        echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" > /etc/apt/sources.list.d/nodesource.list; \
        apt-get update; apt-get install -y --no-install-recommends nodejs; \
        apt-get clean; rm -rf /var/lib/apt/lists/*; \
    fi

# Composer binary from official image
COPY --from=composer:2.8.12 /usr/bin/composer /usr/bin/composer

# PHP configuration tweaks and timezone
RUN set -eux; \
    mv "${PHP_INI_DIR}/php.ini-production" "${PHP_INI_DIR}/php.ini"; \
    ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime; \
    echo 'date.timezone = America/Sao_Paulo' > /usr/local/etc/php/conf.d/timezone.ini; \
    sed -i 's/^max_execution_time\s*=.*/max_execution_time = 360/' "${PHP_INI_DIR}/php.ini"; \
    sed -i 's/^memory_limit\s*=.*/memory_limit = 2048M/' "${PHP_INI_DIR}/php.ini"; \
    sed -i 's/^upload_max_filesize\s*=.*/upload_max_filesize = 600M/' "${PHP_INI_DIR}/php.ini"; \
    sed -i 's/^post_max_size\s*=.*/post_max_size = 600M/' "${PHP_INI_DIR}/php.ini"; \
    sed -i 's/^expose_php\s*=.*/expose_php = Off/' "${PHP_INI_DIR}/php.ini"; \
    sed -i 's/^session\.save_handler\s*=.*/session.save_handler = redis/' "${PHP_INI_DIR}/php.ini" || true; \
    echo "client_max_body_size 600M;" > /etc/nginx/conf.d/client_max_body_size.conf || true; \
    sed -i '/disable ghostscript format types/,+6d' /etc/ImageMagick-6/policy.xml || true

# Create a non-root user to run our app and give it permissions
RUN chsh -s /bin/bash www-data || true

WORKDIR /var/www

# Git safety and copy app configs
RUN git config --system --add safe.directory /var/www || true

USER www-data

COPY docker/configs/etc/nginx/nginx.conf /etc/nginx/nginx.conf
COPY docker/configs/etc/nginx/conf.d/ /etc/nginx/conf.d/
COPY docker/configs/etc/php-fpm.d/default.conf /usr/local/etc/php-fpm.d/default.conf
COPY docker/configs/etc/supervisord.conf /etc/supervisord.conf
COPY docker/configs/php-ini/redis.ini.dist ${PHP_INI_DIR}/conf.d/redis.ini.dist

EXPOSE 80

# Optional healthcheck (uncomment to enable, adjust URL as needed)
#HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
#    CMD curl -fsS -o /dev/null http://127.0.0.1:80/health-check || exit 1

USER root

CMD ["/usr/bin/supervisord", "-c", "/etc/supervisord.conf"]
