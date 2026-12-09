
# Imagem base com Node.js 22
FROM node:22-bookworm-slim

# Configurações da aplicação
ENV NODE_ENV=production
ENV PORT=3000
ENV DATABASE_URL=/data/infraview.db

# Diretório de trabalho
WORKDIR /app

# Dependências do sistema
RUN apt-get update && apt-get install -y --no-install-recommends \
    iputils-ping \
    python3 \
    make \
    g++ \
    && rm -rf /var/lib/apt/lists/*

# Copiar arquivos de dependências
COPY package*.json ./

# Instalar dependências de produção
RUN npm ci --omit=dev

# Copiar código-fonte
COPY . .

# Script de entrada: remove CRLF (arquivo salvo no Windows) e dá permissão de execução
RUN sed -i 's/\r$//' docker-entrypoint.sh && chmod +x docker-entrypoint.sh

# Criar diretório do banco e ajustar permissões
RUN mkdir -p /data && chown -R node:node /app /data

# Executar sem privilégios de root
USER node

# Porta da aplicação
EXPOSE 3000

# Cria ou atualiza o banco e depois inicia o servidor
ENTRYPOINT ["./docker-entrypoint.sh"]
CMD ["npm", "start"]
