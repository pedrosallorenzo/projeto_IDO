# Sistema de Reservas de Salas/Eventos

![CI](https://github.com/pedrosallorenzo/projeto_IDO/actions/workflows/ci.yml/badge.svg)

Projeto desenvolvido para a disciplina de **Integração DevOps — Ciência da Computação 2026/2**.

## Sumário

1. [Integrantes](#1-integrantes)
2. [Visão geral](#2-visão-geral)
3. [Funcionalidades](#3-funcionalidades)
4. [Arquitetura](#4-arquitetura)
5. [Stack](#5-stack)
6. [Estrutura do repositório](#6-estrutura-do-repositório)
7. [Execução local com Docker Compose](#7-execução-local-com-docker-compose)
8. [Execução local sem Docker](#8-execução-local-sem-docker)
9. [Variáveis de ambiente](#9-variáveis-de-ambiente)
10. [Docker](#10-docker)
11. [Testes](#11-testes)
12. [Integração Contínua (CI)](#12-integração-contínua-ci)
13. [Entrega Contínua (CD), GHCR e versionamento](#13-entrega-contínua-cd-ghcr-e-versionamento)
14. [Rollback](#14-rollback)
15. [DevSecOps](#15-devsecops)
16. [Observabilidade](#16-observabilidade)
17. [Cache com Redis](#17-cache-com-redis)
18. [Governança Git](#18-governança-git)
19. [Análise de riscos](#19-análise-de-riscos)
20. [Post-mortem](#20-post-mortem)
21. [Roteiro da live demo](#21-roteiro-da-live-demo)

---

## 1. Integrantes

| Integrante          | Papel           | Responsabilidades                                                                  |
| ------------------- | --------------- | ---------------------------------------------------------------------------------- |
| Mateus Reis         | Desenvolvimento | API FastAPI, regras de negócio, PostgreSQL, Redis, frontend, instrumentação        |
| Victor Marques Talá | Qualidade       | Testes, SAST, scan de dependências e containers, riscos, post-mortem               |
| Pedro Sallorenzo    | Infraestrutura  | Git/GitHub, CI/CD, Docker, GHCR, secrets, versionamento, rollback, observabilidade |

## 2. Visão geral

Sistema para gerenciamento de reservas de salas e eventos. Permite cadastrar usuários e salas, criar, listar e cancelar reservas e consultar a disponibilidade de uma sala.

**Regra de negócio central:** a mesma sala não pode ter duas reservas em horários sobrepostos. Uma reserva nova conflita com uma existente quando:

```text
existente.inicio < nova.fim  E  existente.fim > nova.inicio
```

Nesse caso a API responde `409 Conflict`.

## 3. Funcionalidades

- Cadastro e listagem de usuários (e-mail único)
- Cadastro e listagem de salas (capacidade maior que zero)
- Criação, listagem e cancelamento de reservas
- Validação de conflito de horários (`409`)
- Validação de horário inválido, usuário e sala inexistentes
- Consulta de disponibilidade de salas com cache Redis
- Interface web (HTML, CSS e JavaScript)
- Métricas, logs e dashboards de observabilidade

## 4. Arquitetura

### Aplicação

```mermaid
flowchart LR
    U["Navegador"] -->|HTTP :8000| API["FastAPI<br/>(Uvicorn)"]
    API -->|"/ e /static"| FE["Frontend<br/>HTML/CSS/JS"]
    API -->|SQLAlchemy| PG[("PostgreSQL 16")]
    API -->|cache de disponibilidade| R[("Redis 7")]
```

### Stack completa (Docker Compose local)

```mermaid
flowchart TB
    subgraph APP["Aplicação"]
        API["app<br/>FastAPI :8000"]
        PG[("db<br/>PostgreSQL")]
        R[("redis<br/>Redis")]
        API --> PG
        API --> R
    end

    subgraph OBS["Observabilidade"]
        CAD["cAdvisor :8081"]
        PROM["Prometheus :9090"]
        ALLOY["Grafana Alloy :12345"]
        LOKI["Loki :3100"]
        GRAF["Grafana :3000"]
    end

    PROM -->|"scrape /metrics"| API
    PROM -->|"scrape"| CAD
    CAD -.->|"CPU/memória/rede"| APP
    ALLOY -.->|"stdout dos containers"| APP
    ALLOY -->|push| LOKI
    GRAF -->|PromQL| PROM
    GRAF -->|LogQL| LOKI
```

## 5. Stack

| Camada      | Tecnologia                                                             |
| ----------- | ---------------------------------------------------------------------- |
| Backend     | Python 3.12, FastAPI, Uvicorn                                          |
| Banco e ORM | PostgreSQL 16, SQLAlchemy 2, Psycopg 3                                 |
| Cache       | Redis 7                                                                |
| Frontend    | HTML, CSS, JavaScript                                                  |
| Testes      | Pytest, FastAPI TestClient/HTTPX                                       |
| Containers  | Docker (multi-stage), Docker Compose                                   |
| CI/CD       | GitHub Actions                                                         |
| Registry    | GitHub Container Registry (GHCR)                                       |
| Segurança   | Bandit (SAST), Trivy (dependências, repositório e imagem)              |
| Métricas    | Prometheus v3.14.0, cAdvisor v0.60.6                                   |
| Logs        | Grafana Loki 3.7.7, Grafana Alloy v1.19.2                              |
| Dashboards  | Grafana 13.2.4                                                         |
| Tracing     | OpenTelemetry (Python, instrumentação automática) → Elastic APM 8.15.0 |

As versões das imagens de observabilidade são fixadas (nunca `latest`), para que a stack seja reproduzível e os scans de segurança analisem versões conhecidas.

## 6. Estrutura do repositório

```text
projeto_IDO/
├── .github/workflows/
│   ├── ci.yml                 # testes + docker build (PR e main); reutilizável
│   ├── security.yml           # Bandit + Trivy fs + Trivy image; reutilizável
│   ├── publish.yml            # tag vX.Y.Z → testes → GHCR → deploy homologação
│   └── rollback.yml           # rollback manual para uma tag anterior
├── app/
│   ├── main.py                # cria o FastAPI, rotas, /metrics, /health e frontend
│   ├── metrics.py             # métricas Prometheus (HTTP e negócio)
│   ├── database.py            # engine e sessão SQLAlchemy
│   ├── models.py              # Usuario, Sala, Reserva
│   ├── schemas.py             # validação Pydantic
│   ├── cache.py               # cliente Redis
│   ├── init_db.py             # criação das tabelas
│   ├── routes/                # usuarios, salas, reservas
│   └── static/                # index.html, script.js, style.css
├── observability/
│   ├── prometheus/prometheus.yml
│   ├── grafana/
│   │   ├── provisioning/      # datasources (Prometheus, Loki) e providers
│   │   └── dashboards/        # recursos.json e aplicacao.json, versionados
│   ├── loki/config.yml
│   └── alloy/config.alloy
├── scripts/
│   └── gerar_trafego.sh       # gera tráfego realista para a demo
├── tests/
├── Dockerfile
├── docker-compose.yml         # ambiente local completo (app + observabilidade)
├── docker-compose.homolog.yml # homologação simulada (imagem do GHCR)
├── requirements.txt
└── .env.example
```

## 7. Execução local com Docker Compose

Forma recomendada: sobe a aplicação e toda a stack de observabilidade com um único comando.

```bash
git clone https://github.com/pedrosallorenzo/projeto_IDO.git
cd projeto_IDO
cp .env.example .env          # ajuste a senha do Grafana
docker compose up -d --build
docker compose ps             # todos os serviços devem estar "Up"
```

| Serviço             | URL                                               |
| ------------------- | ------------------------------------------------- |
| Aplicação           | http://localhost:8000                             |
| Documentação da API | http://localhost:8000/docs                        |
| Grafana             | http://localhost:3000 (usuário e senha do `.env`) |
| Prometheus          | http://localhost:9090                             |
| cAdvisor            | http://localhost:8081                             |
| Loki (API)          | http://localhost:3100/ready                       |
| Alloy (UI)          | http://localhost:12345                            |

Para gerar tráfego e ver as métricas e os logs mudando:

```bash
./scripts/gerar_trafego.sh
ROUNDS=100 PAUSE=0.2 ./scripts/gerar_trafego.sh   # carga maior
```

Para encerrar:

```bash
docker compose down        # mantém os dados (volumes)
docker compose down -v     # apaga também os volumes (banco, métricas, logs)
```

> **Atenção:** o PostgreSQL e o Grafana só aplicam a senha na **primeira** inicialização do volume. Se a senha mudar depois, recrie o volume correspondente (veja o [post-mortem](#20-post-mortem)).

## 8. Execução local sem Docker

Requer PostgreSQL e Redis acessíveis localmente.

```bash
python3.12 -m venv .venv
source .venv/bin/activate            # Windows: .\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
cp .env.example .env                 # ajuste DB_* e REDIS_*
python -m app.init_db
uvicorn app.main:app --reload
```

Acesse http://127.0.0.1:8000 e http://127.0.0.1:8000/docs.

## 9. Variáveis de ambiente

O `.env` real **não é versionado** (está no `.gitignore` e no `.dockerignore`). Use o `.env.example` como referência.

| Variável                 | Uso                          | Exemplo                           |
| ------------------------ | ---------------------------- | --------------------------------- |
| `DB_HOST`                | host do PostgreSQL           | `localhost` (no Compose: `db`)    |
| `DB_PORT`                | porta do PostgreSQL          | `5432`                            |
| `DB_NAME`                | nome do banco                | `reservas_salas`                  |
| `DB_USER`                | usuário do banco             | `postgres`                        |
| `DB_PASSWORD`            | senha do banco               | —                                 |
| `REDIS_HOST`             | host do Redis                | `localhost` (no Compose: `redis`) |
| `REDIS_PORT`             | porta do Redis               | `6379`                            |
| `GRAFANA_ADMIN_USER`     | usuário admin do Grafana     | `admin`                           |
| `GRAFANA_ADMIN_PASSWORD` | senha admin do Grafana       | —                                 |
| `OTEL_SDK_DISABLED`      | liga/desliga o OpenTelemetry | `true` (padrão) / `false`         |
| `ELASTIC_OTLP_ENDPOINT`  | APM Server do Elastic        | `http://<host>:8200`              |
| `ELASTIC_OTLP_HEADERS`   | autenticação OTLP            | `Authorization=ApiKey%20<chave>`  |

**Secrets do GitHub Actions** (Settings → Secrets and variables → Actions): `DB_NAME`, `DB_USER` e `DB_PASSWORD`, usados no deploy e no rollback de homologação. O login no GHCR usa o `GITHUB_TOKEN` automático, com permissão `packages: write`.

## 10. Docker

O `Dockerfile` é **multi-stage**, baseado em `python:3.12-slim`:

1. **builder:** instala as dependências do `requirements.txt` em um prefixo isolado;
2. **runtime:** copia apenas as dependências instaladas e o código da aplicação, expõe a porta `8000` e executa o Uvicorn.

Assim, ferramentas e caches de build não vão para a imagem final, que fica menor e com menos superfície de ataque. O `.dockerignore` exclui `.git`, `.venv`, `.env`, testes e caches.

```bash
docker build -t projeto-ido:local .
```

## 11. Testes

```bash
python -m pytest -v
```

Os testes usam SQLite em memória (sobrescrevendo a dependência `get_db`) e precisam de um Redis acessível em `localhost:6379`:

```bash
docker run -d --name redis-test -p 6379:6379 redis:7-alpine
```

A suíte tem **8 testes automatizados**, executados em todo PR, em todo push na `main` e antes de cada release:

| Arquivo | Teste | O que valida |
| --- | --- | --- |
| `test_main.py` | `test_home` | A página inicial é servida (`200`) |
| `test_reservas.py` | `test_criar_reserva_valida` | Reserva válida é criada (`201`) |
| `test_reservas.py` | `test_conflito_de_horario` | Sobreposição na mesma sala é recusada (`409`) |
| `test_reservas.py` | `test_mesmo_horario_em_salas_diferentes` | O mesmo horário em salas diferentes é permitido |
| `test_reservas.py` | `test_horario_invalido` | Fim anterior ao início é recusado (`400`) |
| `test_reservas.py` | `test_listar_reservas` | A listagem retorna as reservas criadas |
| `test_reservas.py` | `test_cancelar_reserva` | Cancelamento de reserva existente |
| `test_reservas.py` | `test_cancelar_reserva_inexistente` | Cancelamento de reserva inexistente (`404`) |

Os testes cobrem a regra de negócio central (conflito de horários) e os principais caminhos de erro das reservas. Além deles, o deploy de homologação roda um smoke test contra a imagem publicada (seção 13).

## 12. Integração Contínua (CI)

Workflow: `.github/workflows/ci.yml`. Executa em todo **Pull Request** e **push para a `main`**, e também é reutilizado pelo `publish.yml` (`workflow_call`).

```mermaid
flowchart LR
    PR["Pull Request<br/>ou push na main"] --> V
    subgraph V["Job: Validate application"]
        direction TB
        V1["Checkout"] --> V2["Python 3.12"] --> V3["Instala dependências"]
        V3 --> V4["compileall"] --> V5["Import FastAPI"] --> V6["Pytest<br/>(serviço Redis)"]
    end
    V --> D
    subgraph D["Job: Docker build"]
        direction TB
        D1["Buildx + cache GHA"] --> D2["Build da imagem<br/>(sem push)"] --> D3["Smoke test<br/>import app.main"]
    end
    D --> OK["Merge liberado"]
```

Em paralelo, o workflow `.github/workflows/security.yml` roda o job **Security Analysis** (ver [DevSecOps](#15-devsecops)).

Os três jobs (`Validate application`, `Docker build` e `Security Analysis`) são **status checks obrigatórios** no ruleset da `main`.

## 13. Entrega Contínua (CD), GHCR e versionamento

Workflow: `.github/workflows/publish.yml`, disparado por **tags semânticas** `vMAJOR.MINOR.PATCH`.

```mermaid
flowchart LR
    T["git tag vX.Y.Z<br/>git push origin vX.Y.Z"] --> TE["Testes<br/>(reutiliza ci.yml)"]
    T --> SE["Segurança<br/>(reutiliza security.yml)"]
    TE -->|sucesso| B["Build + push<br/>ghcr.io/pedrosallorenzo/projeto-ido<br/>:vX.Y.Z e :latest"]
    SE -->|sucesso| B
    B --> DP["Deploy homologação<br/>docker-compose.homolog.yml"]
    DP --> ST["Smoke test HTTP<br/>+ redis-cli ping"]
    ST --> DOWN["Encerra ambiente"]
    TE -->|falha| X["Publicação bloqueada"]
    SE -->|falha| X
```

- **Versionamento semântico:** `MAJOR` (mudança incompatível), `MINOR` (funcionalidade nova) e `PATCH` (correção). Tags publicadas: `v1.0.0`, `v1.1.0`, `v1.1.1` e `v1.2.0` (primeira release com testes, scans de segurança e smoke test no pipeline, concluída em 2m30s).
- **GHCR:** imagem pública em `ghcr.io/pedrosallorenzo/projeto-ido`.
- **Homologação simulada:** o `docker-compose.homolog.yml` sobe a imagem publicada (`IMAGE_TAG`), o PostgreSQL e o Redis no runner do GitHub Actions, com credenciais vindas dos GitHub Secrets. A decisão de não usar nuvem foi consciente: o requisito pede um ambiente de homologação/produção **simulado**.

Para publicar uma versão:

```bash
git checkout main && git pull
git tag v1.2.0
git push origin v1.2.0
```

## 14. Rollback

Workflow manual: `.github/workflows/rollback.yml` (**Rollback Homologation**).

```mermaid
flowchart LR
    U["Actions → Rollback Homologation<br/>Run workflow (image_tag)"] --> P["Pull da imagem<br/>GHCR :image_tag"]
    P --> D["Deploy homologação"]
    D --> H["Aguarda a aplicação responder"]
    H --> OK["Rollback concluído"]
```

Como cada versão fica imutável no GHCR, voltar para uma versão anterior é só implantar a tag antiga, sem rebuild. Rollback comprovado na A2 para a `v1.0.0`.

## 15. DevSecOps

Workflow: `.github/workflows/security.yml` (job **Security Analysis**). Roda em todo PR e push na `main` e é reutilizado pelo `publish.yml`, então **nenhuma imagem é publicada sem passar pelos scans**.

| Etapa                              | Ferramenta                   | O que analisa                                | Política de bloqueio                                                      |
| ---------------------------------- | ---------------------------- | -------------------------------------------- | ------------------------------------------------------------------------- |
| SAST                               | Bandit (`bandit -r app -ll`) | código Python da aplicação                   | falha com achados de severidade média ou maior                            |
| Scan de dependências e repositório | Trivy `fs`                   | `requirements.txt` e arquivos do repositório | falha com HIGH/CRITICAL que tenham correção disponível (`ignore-unfixed`) |
| Scan de container                  | Trivy `image`                | imagem Docker construída no próprio job      | falha com HIGH/CRITICAL que tenham correção disponível                    |

Decisões de segurança:

- **`ignore-unfixed`:** vulnerabilidades sem correção publicada não bloqueiam o pipeline (não há ação possível), mas seguem visíveis no relatório.
- **`apt-get upgrade` na imagem:** aplica as correções de segurança dos pacotes do sistema da imagem base, eliminando os achados do Trivy.
- **Actions de terceiros fixadas por SHA:** a `aquasecurity/trivy-action` é referenciada pelo commit (`@a9c7b0f…  # v0.36.0`), não pela tag. Em março de 2026 essa action sofreu um ataque de cadeia de suprimentos (CVE-2026-33634) em que quase todas as tags de versão foram reescritas para apontar para código malicioso. Tags são mutáveis; SHAs não.

Pipeline DevSecOps alvo:

```mermaid
flowchart LR
    C["Commit / PR"] --> T["Testes"]
    T --> S["SAST"]
    T --> DS["Scan de dependências"]
    S --> B["Docker build"]
    DS --> B
    B --> TR["Trivy<br/>(imagem)"]
    TR --> M["Merge na main"]
    M --> TAG["Tag vX.Y.Z"]
    TAG --> P["GHCR"] --> H["Deploy homologação"] --> O["Métricas e logs<br/>no Grafana"]
```

## 16. Observabilidade

Tudo é **provisionado por código**: `docker compose up -d` sobe a stack e o Grafana já inicia com os datasources e dashboards, sem configuração manual.

### Métricas: Prometheus

- Configuração: `observability/prometheus/prometheus.yml`, com intervalo de coleta de **5s** para que os gráficos reajam rápido na demo.
- Alvos: `prometheus`, `cadvisor:8080` e `app:8000/metrics`.
- Verificação: http://localhost:9090/targets

### Consumo de recursos: cAdvisor

Expõe CPU, memória (`container_memory_working_set_bytes`) e rede de cada container. No Docker Desktop, precisa dos sockets do Docker e do containerd montados (veja o post-mortem).

### Métricas da aplicação

A API expõe `GET /metrics` no formato do Prometheus (biblioteca `prometheus_client`), alimentado por um middleware que mede todas as requisições:

| Métrica                                                                                                       | Tipo      | Labels                     | Uso no dashboard                                          |
| ------------------------------------------------------------------------------------------------------------- | --------- | -------------------------- | --------------------------------------------------------- |
| `http_requests_total`                                                                                         | Counter   | `method`, `path`, `status` | tráfego, status HTTP, taxa de erros e métricas de negócio |
| `http_request_duration_seconds`                                                                               | Histogram | `method`, `path`           | latência média e p95                                      |
| `reservas_criadas_total`, `reservas_canceladas_total`, `reservas_rejeitadas_total`, `conflitos_reserva_total` | Counter   | —                          | definidas para uso futuro                                 |

`GET /health` responde `{"status": "ok"}` e é usado como verificação de disponibilidade.

Decisões no dashboard (Infra), para lidar com limitações atuais da instrumentação:

- `/metrics` e `/health` são **excluídos** de todas as consultas, para que a coleta do Prometheus a cada 5s não infle o tráfego nem distorça a latência.
- As métricas de negócio são **derivadas de `http_requests_total`**: criadas = `POST /reservas` 201; conflitos = 409; rejeitadas = qualquer 4xx; canceladas = `DELETE /reservas/{id}` 200.
- O label `path` contém o ID da reserva (`/reservas/17`), então cada cancelamento gera uma série nova, que `rate()` não enxerga. Os cancelamentos são contados pelo **número de séries novas** no período, e as rotas com ID são agrupadas como `/reservas/{id}`.

### Logs: Grafana Alloy + Loki

- O **Alloy** descobre, via Docker, apenas os containers do projeto Compose `projeto_ido` e envia o stdout/stderr ao **Loki** com os labels `container` e `service`.
- O Alloy substitui o Promtail, que foi descontinuado.
- Retenção de 7 dias no Loki.

### Tracing: OpenTelemetry + Elastic APM

A API é instrumentada com **OpenTelemetry** sem alterar o código: o container inicia com `opentelemetry-instrument uvicorn ...`, que instrumenta automaticamente FastAPI, SQLAlchemy/Psycopg e Redis. Os traces são enviados por **OTLP/HTTP** ao **APM Server do Elastic** (ambiente da disciplina) e visualizados no Kibana, em **Observability → APM → Services → `projeto-ido-reservas`**.

```mermaid
flowchart LR
    API["API FastAPI<br/>opentelemetry-instrument"] -->|"OTLP/HTTP + ApiKey"| APM["Elastic APM Server<br/>:8200"]
    APM --> ES[("Elasticsearch")]
    ES --> KB["Kibana<br/>Observability → APM"]
```

Exemplo do que um trace mostra:

| Requisição             | Spans                                                                       |
| ---------------------- | --------------------------------------------------------------------------- |
| `POST /reservas` → 201 | SELECT usuário → SELECT sala → SELECT conflito → INSERT → SCAN/DEL no Redis |
| `POST /reservas` → 409 | SELECT usuário → SELECT sala → SELECT conflito (para aqui; nada é gravado)  |

Configuração:

- A imagem traz o OpenTelemetry **desligado por padrão** (`OTEL_SDK_DISABLED=true`), com protocolo `http/protobuf`, sem métricas e logs do OTel e com `/metrics` e `/health` excluídos dos traces (a coleta do Prometheus a cada 5s inundaria o Elastic).
- Para ativar localmente, defina no `.env`: `OTEL_SDK_DISABLED=false`, `ELASTIC_OTLP_ENDPOINT` e `ELASTIC_OTLP_HEADERS`.
- Se o Elastic ficar indisponível, a API continua respondendo normalmente; apenas o envio dos traces falha, com aviso no log.
- A homologação não ativa o OpenTelemetry, para manter o rollback compatível com imagens antigas, que não têm o pacote.

### Grafana

- Datasources provisionados: `Prometheus` (uid `prometheus`) e `Loki` (uid `loki`).
- Dashboards na pasta **Reservas**:
  - **Reservas - Recursos dos Containers:** CPU, memória e rede por container;
  - **Reservas - Aplicação:** tráfego (req/min por rota e por status), taxa de erros 4xx/5xx, latência média e p95 (geral e por rota), reservas criadas, conflitos, rejeitadas e canceladas, CPU e memória da API e um painel de logs 4xx/5xx do Loki — os quatro sinais de ouro, negócio e logs em uma única tela.

> Arquivos em `provisioning/` só são lidos quando o Grafana inicia. Depois de alterá-los, rode `docker compose restart grafana`. Não crie datasources pela interface: tudo deve ser reproduzível pelo Git.

### Consultas úteis

| Objetivo                     | Consulta                                                                                                            |
| ---------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| CPU por container (%)        | `sum by (name) (rate(container_cpu_usage_seconds_total{name=~"reservas_.*"}[1m])) * 100`                            |
| Memória por container        | `sum by (name) (container_memory_working_set_bytes{name=~"reservas_.*"})`                                           |
| Tráfego (req/min)            | `sum(rate(http_requests_total{path!~"/metrics\|/health"}[1m])) * 60`                                                |
| Latência p95                 | `histogram_quantile(0.95, sum by (le) (rate(http_request_duration_seconds_bucket{path!~"/metrics\|/health"}[1m])))` |
| Logs da API                  | `{service="app"}`                                                                                                   |
| Conflitos de reserva (logs)  | `{service="app"} \|= "409"`                                                                                         |
| Volume de logs por container | `sum by (container) (count_over_time({service=~".+"} [1m]))`                                                        |

## 17. Cache com Redis

O Redis armazena temporariamente as consultas de disponibilidade de salas. Quando uma consulta é feita, a aplicação verifica primeiro o cache; se a resposta não estiver lá, consulta o PostgreSQL e grava o resultado com expiração. Ao criar ou cancelar uma reserva, o cache da sala é invalidado para evitar dados desatualizados.

## 18. Governança Git

- **Trunk-Based Development** com branches curtas: `feature/`, `fix/`, `qa/`, `infra/`, `docs/`.
- A `main` é protegida por **ruleset**:
  - Pull Request obrigatório, com pelo menos 1 aprovação;
  - status checks obrigatórios: `Validate application` e `Docker build`;
  - bloqueio de force push e de exclusão da branch.
- Commits seguem prefixos convencionais: `feature:`, `fix:`, `ci:`, `infra:`, `test:`, `docs:`.

## 19. Análise de riscos

Riscos identificados para a aplicação e para o pipeline, com a mitigação adotada ou a melhoria planejada.

| #   | Risco                                                             | Prob. | Impacto | Mitigação atual / planejada                                                                                                                  |
| --- | ----------------------------------------------------------------- | ----- | ------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| R1  | Exposição de secrets (senhas no código ou no Git)                 | Média | Alto    | `.env` fora do Git e da imagem; GitHub Secrets no CD; `GITHUB_TOKEN` com escopo mínimo                                                       |
| R2  | Vulnerabilidade em dependência Python                             | Média | Alto    | Trivy `fs` no CI e na release, bloqueando HIGH/CRITICAL com correção; versões fixadas no `requirements.txt`                                  |
| R3  | Vulnerabilidade na imagem Docker                                  | Média | Alto    | Base `slim`, multi-stage, `apt-get upgrade`; Trivy `image` bloqueando HIGH/CRITICAL com correção                                             |
| R4  | PostgreSQL indisponível                                           | Baixa | Alto    | Healthcheck no Compose; app só inicia com o banco saudável; `/health` disponível para smoke test. Melhoria planejada: `/health` verificar PostgreSQL e Redis e responder `503` em falha |
| R5  | Redis indisponível                                                | Baixa | Médio   | Risco conhecido: uma falha do Redis na invalidação do cache gera `500` mesmo com a reserva gravada (incidente 8). Melhoria planejada: invalidação tolerante a falha, com log de aviso       |
| R6  | Reservas conflitantes                                             | Média | Médio   | Validação de sobreposição com `409`; testes automatizados                                                                                    |
| R7  | Deploy de versão quebrada                                         | Média | Alto    | Testes obrigatórios antes do publish; smoke test em homologação; rollback por tag                                                            |
| R8  | Falta de visibilidade operacional                                 | Média | Médio   | Prometheus, Grafana, Loki e dashboards provisionados                                                                                         |
| R9  | Acesso privilegiado ao Docker pela stack de observabilidade       | Baixa | Alto    | cAdvisor e Alloy montam `docker.sock` (somente no ambiente local/demo); imagens oficiais com versão fixada                                   |
| R10 | Credenciais padrão em ambiente local                              | Média | Baixo   | Senha do Grafana via `.env`; credenciais do banco local só para desenvolvimento                                                              |
| R11 | Comprometimento de action de terceiros no pipeline (supply chain) | Baixa | Alto    | `trivy-action` fixada por SHA; resposta ao incidente CVE-2026-33634                                                                          |
| R12 | API key do Elastic trafegando sem criptografia                    | Média | Médio   | O endpoint do ambiente da disciplina usa `http://`; a chave fica só no `.env` e nunca é versionada                                           |
| R13 | Elastic indisponível                                              | Média | Baixo   | Telemetria desacoplada: a falha de exportação não afeta a API (validado)                                                                     |

## 20. Post-mortem

Incidentes reais ocorridos durante o projeto:

| #   | Incidente                               | Sintoma                                                                                               | Causa raiz                                                                                                                                                  | Correção                                                                         | Lição / prevenção                                                                        |
| --- | --------------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| 1   | `requirements.txt` em UTF-16            | GitHub tratava o arquivo como binário; instalação falhava                                             | Arquivo salvo com codificação UTF-16 LE (diagnóstico: `file requirements.txt`)                                                                              | Conversão para UTF-8                                                             | Padronizar UTF-8 no editor; revisar diffs "binários" no PR                               |
| 2   | Comando `pip` incorreto no CI           | Falha no passo de instalação                                                                          | Comando inválido no workflow                                                                                                                                | `python -m pip install --upgrade pip`                                            | Validar workflows (hoje com `actionlint`)                                                |
| 3   | Action de checkout errada               | Falha logo no primeiro passo do CI                                                                    | Referência de action incorreta                                                                                                                              | `actions/checkout@v4`                                                            | Fixar versões oficiais das actions                                                       |
| 4   | Redis ausente no CI                     | `redis.exceptions.ConnectionError ... localhost:6379`                                                 | Testes passaram a depender do Redis, mas o CI não tinha o serviço                                                                                           | Serviço `redis:7-alpine` com healthcheck no CI                                   | Toda dependência de teste deve ser declarada no pipeline                                 |
| 5   | Dois arquivos Compose                   | Comportamento diferente conforme o comando                                                            | `compose.yaml` e `docker-compose.yml` coexistindo                                                                                                           | Remoção do duplicado                                                             | Um único arquivo Compose oficial por ambiente                                            |
| 6   | `DB_PASSWORD` ausente no deploy         | `Database is uninitialized and superuser password is not specified`                                   | Secret não chegava ao workflow                                                                                                                              | Recriação dos Repository Secrets; passo de diagnóstico com logs do banco         | Checar secrets antes do deploy; logs automáticos em caso de falha                        |
| 7   | Volume do Postgres com senha antiga     | App em `Exited (1)`: `password authentication failed`                                                 | Postgres só aplica `POSTGRES_PASSWORD` na 1ª inicialização do volume                                                                                        | `docker compose down -v` (ambiente local)                                        | Documentar o comportamento; não reutilizar volumes entre configurações                   |
| 8   | `REDIS_HOST` ausente no Compose local   | `POST /reservas` → 500 com `localhost:6379 Connection refused`; **a reserva era gravada mesmo assim** | `cache.py` usa `localhost` como padrão; dentro do container isso não é o Redis                                                                              | `REDIS_HOST: redis` no Compose (PR #21)                                          | Paridade de variáveis entre os Composes; invalidação de cache tolerante a falha          |
| 9   | Tag do cAdvisor inexistente             | `ghcr.io/google/cadvisor:v0.56.2: not found`                                                          | Registry oficial mudou de `gcr.io` para `ghcr.io`, e a tag não existia lá                                                                                   | Tag confirmada no registry: `v0.60.6`                                            | Confirmar a tag no registry antes de fixar versões                                       |
| 10  | cAdvisor sem métricas por container     | Consultas vazias; log: `docker container factory failed`                                              | No Docker Desktop, montar `/var/run` não expõe o socket; o cAdvisor recente também exige o socket do containerd                                             | Montagem explícita de `/var/run/docker.sock` e `/run/containerd/containerd.sock` | Diagnosticar pelo log do componente antes de alterar a configuração                      |
| 11  | Datasource Loki sem URL                 | Explore: `unsupported protocol scheme ""`                                                             | Provisionamento só é lido no start do Grafana; datasource criado manualmente pela UI                                                                        | Remoção do datasource manual + `docker compose restart grafana`                  | Reiniciar o Grafana ao mudar o provisionamento; nada configurado pela UI                 |
| 12  | Check obrigatório travado em "Expected" | PR com `Security Analysis — Waiting for status to be reported` e merge bloqueado                      | Branch criada antes do merge do `security.yml`: o workflow não existia nela                                                                                 | `git merge origin/main` na branch + push                                         | Ao criar um check obrigatório novo, atualizar as branches abertas                        |
| 13  | `.env` com linhas grudadas              | OpenTelemetry não ligava (`OTEL_SDK_DISABLED=true` no container)                                      | `.env` sem quebra de linha final; `echo >>` colou a variável na linha da senha do Grafana                                                                   | Separação da linha                                                               | Usar `printf '\n...'` ou conferir a última linha antes de anexar                         |
| 14  | `ENV` no estágio errado do Dockerfile   | Variáveis `OTEL_*` ausentes no container                                                              | Bloco editado no estágio `builder`, que não vai para a imagem final                                                                                         | `ENV` movido para o estágio de runtime                                           | Em multi-stage, conferir com `grep -n "^FROM\|^ENV"` em qual estágio a mudança está      |
| 15  | Cancelamentos invisíveis no dashboard   | Painel de canceladas sempre em zero, apesar de haver `DELETE` com 200                                 | O label `path` usa a URL com o ID; cada cancelamento cria uma série nova já com valor 1, e `rate()`/`increase()` não detectam aumento em série recém-criada | Contagem de séries novas no período; rotas com ID agrupadas na consulta          | Labels devem usar o template da rota (`/reservas/{reserva_id}`), nunca valores variáveis |

## 21. Roteiro da live demo

1. Aplicação e stack no ar (`docker compose ps`; Grafana aberto).
2. Pequena alteração em uma branch → commit → push → PR.
3. CI no PR: testes → Docker build, em paralelo com o Security Analysis (Bandit → Trivy fs → Trivy image).
4. Aprovação e merge na `main`.
5. Tag `vX.Y.Z` → testes → build → GHCR → deploy em homologação → smoke test.
6. `./scripts/gerar_trafego.sh` → reservas, conflitos e cancelamentos.
7. Grafana, dashboard **Reservas - Aplicação**: tráfego, latência, erros, recursos e métricas de negócio mudando em tempo real.
8. Grafana Explore (Loki): logs dos conflitos e erros correlacionados com as métricas.
9. Kibana (Elastic APM): trace de uma reserva com 409, mostrando a consulta de conflito no banco.
10. (Opcional) Rollback para a versão anterior pelo workflow manual.
