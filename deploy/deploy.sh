#!/bin/sh
# Usage : sh deploy.sh <tag-de-l-image> <chemin-du-registre-du-projet>
set -eu

cd /opt/app

IMAGE_TAG="$1"
REGISTRY_IMAGE="$2"*
export IMAGE_TAG REGISTRY_IMAGE

# Si une étape échoue, on relance la dernière version qui avait fonctionné
rollback() {
    echo "Échec du déploiement : retour à la version précédente" >&2
    if [ -f .env ]; then
        env -u IMAGE_TAG -u REGISTRY_IMAGE docker compose up -d --wait --remove-orphans || true
    fi
}
trap 'status=$?; if [ "$status" -ne 0 ]; then rollback; fi' EXIT

# 1. Télécharger les nouvelles images de l'application
docker compose pull app web

# 2. S'assurer que la base tourne, puis appliquer les migrations
#    (Symfony + Doctrine : adapte ou supprime cette ligne sinon)
docker compose up -d --wait db
docker compose run --rm app php bin/console doctrine:migrations:migrate --no-interaction --allow-no-migration

# 3. Remplacer les conteneurs et attendre qu'ils soient prêts
docker compose up -d --wait --remove-orphans

# 4. Recharger Caddy au cas où le Caddyfile a changé
docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile

# 5. Succès : mémoriser la version pour un éventuel retour arrière
if [ -f .env ]; then cp .env .env.previous; fi
printf 'REGISTRY_IMAGE=%s\nIMAGE_TAG=%s\n' "$REGISTRY_IMAGE" "$IMAGE_TAG" > .env

# 6. Supprimer les images devenues orphelines
docker image prune -f
