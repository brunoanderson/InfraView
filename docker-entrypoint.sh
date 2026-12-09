#!/bin/sh
# Prepara o banco antes de iniciar o servidor.
set -e

if [ ! -f "$DATABASE_URL" ]; then
  echo "[docker] Banco não encontrado em $DATABASE_URL: criando (migrations + super admin + categorias)..."
  npm run db:reset
else
  echo "[docker] Banco encontrado: aplicando migrations pendentes..."
  npm run db:migrate
fi

exec "$@"
