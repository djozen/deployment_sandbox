# syntax=docker/dockerfile:1

# Étape 1 : dépendances PHP de production
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
# --ignore-platform-reqs : l'image composer n'a pas toutes les extensions PHP,
# elles sont installées dans l'étape 3
RUN composer install --no-dev --optimize-autoloader --no-scripts --no-interaction --ignore-platform-reqs

# Étape 2 : compilation des assets front-end
FROM node:lts AS assets
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# Étape 3 : image PHP-FPM de production
FROM php:8.5-fpm-alpine AS php
WORKDIR /var/www/html

COPY --from=mlocati/php-extension-installer:latest /usr/bin/install-php-extensions /usr/local/bin/
RUN install-php-extensions intl pdo_mysql

COPY docker/php/opcache.ini /usr/local/etc/php/conf.d/opcache.ini

COPY . .
COPY --from=vendor /app/vendor ./vendor
COPY --from=assets /app/public/build ./public/build

RUN addgroup -g 1000 app && adduser -G app -u 1000 -D app \
    && mkdir -p var/cache var/log \
    && chown -R app:app var
USER app
CMD ["php-fpm"]

# Étape 4 : image Nginx avec les fichiers publics (cible "web")
FROM nginx:1.31-alpine AS web
COPY docker/nginx/default.conf /etc/nginx/conf.d/default.conf
COPY --from=php /var/www/html/public /var/www/html/public
