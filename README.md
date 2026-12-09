# InfraView

Painel NOC para monitorar os dispositivos de uma rede local: roteadores, access points, câmeras, inversores, servidores e qualquer equipamento com IP.

- Verificação automática por *ping, **TCP* ou *HTTP*, em intervalo configurável.
- Alertas de *queda, **latência alta* e *perda de pacotes*, resolvidos sozinhos quando o problema acaba.
- Telas de visão geral, dispositivos, categorias, alertas, eventos e relatórios, e usuários.
- Perfis *super admin, **admin* e *usuário*, com uma conta raiz protegida.

*Stack:* Node.js 22+, Express 5, SQLite (better-sqlite3), zod, JWT, bcryptjs, helmet, Docker.

## Subir em produção (Docker)

bash
git clone https://github.com/brunoanderson/InfraView

cd InfraView

cp .env.example .env        # edite JWT_SECRET, SEED_ADMIN_PASSWORD e CORS_ORIGIN

docker compose up -d --build


Acesse http://localhost:3000 e entre com SEED_ADMIN_EMAIL e SEED_ADMIN_PASSWORD do .env.

- Na primeira subida, o container cria o banco (tabelas, conta raiz e categorias). Nas seguintes, aplica só as migrations pendentes, mantendo os dados.
- O banco fica no volume infraview_data e sobrevive à recriação do container.
- O container roda sem root e com a permissão NET_RAW, necessária para o ping.
- Dentro do container, 127.0.0.1 é o próprio container. Para monitorar a máquina hospedeira, use o IP dela na rede.

bash
docker compose logs -f infraview   # log
docker compose down                # parar, mantendo o banco
docker compose down -v             # parar e apagar o banco


Para gerar um JWT_SECRET forte:

bash
node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"


## Ambiente de testes

Para validar mudanças antes de subir para produção, rode o InfraView direto na máquina com dispositivos simulados: um online, um offline, um lento e um que perde pacotes. Ele usa um banco próprio (./db/infraview.db), separado do volume de produção.

bash
npm install
cp .env.example .env
npm run demo


- Os dispositivos simulados ficam nas portas 7010, 7011 e 7012, e mais um alvo fechado na porta 9.
- Digite a e Enter para derrubar e religar os alvos e ver a queda e a recuperação. Ctrl+C encerra tudo.
- Com MONITOR_INTERVAL_SECONDS=5 no .env, as mudanças aparecem em segundos.
- O ambiente usa a porta 3000. Se o container estiver no ar na mesma máquina, pare com docker compose down antes, ou mude PORT no .env.

Para desenvolver sem os dispositivos simulados, use npm run dev.

## Configuração (.env)

| Variável | Padrão | Descrição |
|---|---|---|
| NODE_ENV | development | development, production ou test |
| PORT | 3000 | Porta do servidor (no Docker, mantenha 3000) |
| DATABASE_URL | ./db/infraview.db | Arquivo do banco SQLite |
| JWT_SECRET | — | Segredo dos tokens, mínimo de 32 caracteres |
| JWT_EXPIRES_IN | 8h | Validade do token |
| CORS_ORIGIN | http://localhost:3000 | Origens aceitas, separadas por vírgula |
| SEED_ADMIN_NAME / _EMAIL / _PASSWORD | — | Dados da conta raiz criada com o banco |
| MONITOR_ENABLED | true | Liga o monitoramento automático |
| MONITOR_INTERVAL_SECONDS | 30 | Intervalo entre verificações (5 a 3600) |
| MONITOR_TIMEOUT_MS | 2000 | Tempo máximo de cada verificação |
| MONITOR_FAILURE_THRESHOLD | 3 | Falhas seguidas até marcar offline |

## Banco de dados

| Comando | O que faz |
|---|---|
| npm run db:migrate | Aplica as migrations pendentes, mantendo os dados |
| npm run db:reset | Apaga e recria o banco com a conta raiz e as categorias |
| npm run db:reset:demo | O mesmo, com os dispositivos simulados |

db:reset apaga todos os dados. Pare o servidor antes de rodar. Se a API responder 503 DATABASE_OUTDATED, rode npm run db:migrate.

## Perfis de acesso

| Perfil | Pode |
|---|---|
| Super admin | Tudo, inclusive gerenciar usuários |
| Admin | Criar, editar, pausar e excluir dispositivos; reconhecer alertas |
| Usuário | Só leitura |

- A *conta raiz* não pode ser alterada nem excluída; só ela troca a própria senha.
- O cadastro público sempre cria *usuário*.
- Mudanças de perfil valem na hora, porque o perfil é lido do banco a cada requisição.
- O login aceita 10 tentativas erradas a cada 15 minutos por IP.

## Monitorando dispositivos

| Tipo | Como verifica | Quando usar |
|---|---|---|
| ping | ICMP | Padrão |
| tcp | Conexão numa porta | Equipamento que bloqueia ping (ex.: 443, 554) |
| http | GET em http://host:porta/ | Detectar servidor lento |

Cada dispositivo tem limite de latência e de perda; passar de um deles coloca o dispositivo em atenção. A queda é confirmada após 3 falhas seguidas.

## Testes

bash
npm test


Os testes usam um banco em memória e não tocam no .env nem no banco local.

## Checklist de produção

- [ ] Trocar JWT_SECRET e SEED_ADMIN_PASSWORD do .env.example.
- [ ] Definir CORS_ORIGIN com o endereço real.
- [ ] Atrás de proxy reverso, configurar trust proxy para o limite de login funcionar por IP real.
- [ ] Saber que um token continua válido até expirar, mesmo após troca de senha.

## Referência da API

### Arquitetura

As requisições passam por rota, controller, service e model. Os controllers chamam só services, e só os models acessam o banco, com SQL puro. A validação de entrada usa zod, e todos os erros passam por um tratador central.

### Login

POST /api/auth/login com email e password devolve 200:

json
{
  "user": { "id": 1, "name": "Administrador", "email": "admin@infraview.local",
            "role": "superadmin", "isRoot": true, "createdAt": "2026-11-25T09:33:42.178Z" },
  "token": "eyJhbGciOiJIUzI1NiIs..."
}


Envie o token no cabeçalho Authorization: Bearer <token>. Ele carrega só o id do usuário; o perfil é sempre lido do banco.

### Rotas

Todas ficam sob /api. "Autenticado" vale para os três perfis; "Admin" vale para admin e super admin.

| Método | Rota | Acesso | O que faz |
|---|---|---|---|
| GET | /api/health | Público | Estado da API e do banco |
| POST | /api/auth/register | Público (limite de tentativas) | Cadastro; sempre cria perfil usuário |
| POST | /api/auth/login | Público (limite de tentativas) | Login; devolve o token |
| GET | /api/auth/me | Autenticado | Dados do usuário logado |
| GET | /api/devices | Autenticado | Lista os dispositivos, com filtros |
| GET | /api/devices/measurements | Autenticado | Histórico recente de latência de todos os dispositivos |
| GET | /api/devices/:id | Autenticado | Detalhe de um dispositivo |
| GET | /api/devices/:id/measurements | Autenticado | Histórico de verificações de um dispositivo |
| POST | /api/devices | Admin | Cadastra um dispositivo |
| PUT | /api/devices/:id | Admin | Edita, pausa ou retoma um dispositivo |
| DELETE | /api/devices/:id | Admin | Exclui um dispositivo |
| POST | /api/devices/:id/check | Admin | Verifica o dispositivo na hora |
| GET | /api/categories | Autenticado | Lista as categorias |
| GET | /api/events | Autenticado | Eventos (quedas, latência, perda), com filtros |
| GET | /api/alerts | Autenticado | Alertas, com filtros e contagens |
| PATCH | /api/alerts/:id/ack | Admin | Reconhece um alerta |
| GET | /api/dashboard/summary | Autenticado | Números da visão geral |
| GET | /api/monitor/status | Autenticado | Estado do monitor (última e próxima rodada) |
| GET | /api/users | Super admin | Lista os usuários |
| POST | /api/users | Super admin | Cria um usuário com qualquer perfil |
| PATCH | /api/users/:id | Super admin | Edita nome, e-mail, perfil ou senha |
| DELETE | /api/users/:id | Super admin | Exclui um usuário |

### Senhas e limite de tentativas

- *Senha:* de 8 a 72 caracteres, com pelo menos uma letra e um número.
- *Login:* só as tentativas erradas contam, 10 a cada 15 minutos por IP.
- *Cadastro:* todas as requisições contam, 10 a cada 15 minutos por IP.
- Os dois limites têm contadores separados e respondem 429 quando estouram.

### Regras de usuários

| Situação | Resposta |
|---|---|
| Alterar nome, e-mail ou perfil da conta raiz | 409 |
| Excluir a conta raiz | 409 |
| Outro super admin trocar a senha da raiz | 403 |
| Rebaixar ou excluir a própria conta | 409 |
| Admin ou usuário em qualquer rota de usuários | 403 |
| Usuário excluído usando um token antigo | 401 |
| Enviar role no cadastro público ou is_root em qualquer rota | ignorado ou rejeitado |

Alertas reconhecidos por um usuário excluído continuam no histórico como "usuário removido".

### Formato dos erros

json
{ "error": { "code": "VALIDATION_ERROR", "message": "...", "details": [ { "field": "host", "message": "..." } ] } }


details aparece só em erros de validação e em alguns conflitos. Stack trace e mensagens do SQLite ficam só no log do servidor. O corpo da requisição é limitado a 10 KB.

| Status | Códigos |
|---|---|
| 400 | VALIDATION_ERROR, INVALID_JSON, BAD_REQUEST |
| 401 | UNAUTHORIZED, INVALID_CREDENTIALS, TOKEN_EXPIRED, INVALID_TOKEN |
| 403 | FORBIDDEN |
| 404 | NOT_FOUND |
| 409 | CONFLICT (e-mail ou nome repetido, alerta já reconhecido, alteração da conta raiz) |
| 413 | PAYLOAD_TOO_LARGE |
| 429 | TOO_MANY_REQUESTS |
| 500 | INTERNAL_ERROR |
| 503 | DATABASE_UNAVAILABLE (banco ausente; rode npm run db:reset) |
| 503 | DATABASE_OUTDATED (migration pendente; rode npm run db:migrate) |

O GET /api/health verifica o banco e responde 503 DATABASE_OUTDATED enquanto houver migration pendente.

## Equipe

Vinícius Ribeiro Maia, Bruno Anderson e Arthur Rodrigues.





















































































































































































































































































