# Sistema de Reservas de Salas/Eventos

Projeto desenvolvido para a disciplina de Integração DevOps — Ciência da Computação 2026/2.

## 1. Integrantes

- Mateus Reis — Desenvolvimento
- Victor Marques Talá — Qualidade (QA)
- Pedro Sallorenzo — Infraestrutura

## 2. Sobre o projeto

O projeto consiste em um sistema para gerenciamento de reservas de salas e eventos.

A aplicação permite cadastrar usuários e salas, criar e cancelar reservas e consultar a disponibilidade de uma sala em determinado período.

Uma das principais regras de negócio é impedir que duas reservas sejam realizadas para a mesma sala em horários conflitantes.

O projeto também aplica práticas de DevOps e DevSecOps, utilizando integração contínua, entrega contínua, containers, testes automatizados, análise de segurança e ferramentas de observabilidade.

## 3. Funcionalidades

- Cadastro e listagem de usuários
- Cadastro e listagem de salas
- Criação de reservas
- Listagem de reservas
- Cancelamento de reservas
- Validação de conflito de horários
- Consulta de disponibilidade de salas
- Cache de disponibilidade com Redis
- Interface web para interação com o sistema

## 4. Tecnologias utilizadas

### Aplicação

- Python
- FastAPI
- SQLAlchemy
- PostgreSQL
- Redis
- HTML
- CSS
- JavaScript

### Qualidade e segurança

- Pytest
- Bandit
- Trivy

### DevOps

- Git
- GitHub
- GitHub Actions
- Docker
- Docker Compose
- GitHub Container Registry (GHCR)

### Observabilidade

- Prometheus
- Grafana
- Loki
- Grafana Alloy
- cAdvisor

## 5. Arquitetura da solução

A aplicação possui uma API desenvolvida em FastAPI, responsável pela lógica do sistema e pela comunicação com os demais serviços.

O PostgreSQL é utilizado como banco de dados principal e o Redis é utilizado como cache para consultas de disponibilidade.

A stack de observabilidade utiliza Prometheus, Grafana, Loki, Alloy e cAdvisor.

```mermaid
flowchart LR
    U[Usuário] --> WEB[Interface Web]
    WEB --> API[FastAPI]

    API --> DB[(PostgreSQL)]
    API --> REDIS[(Redis)]

    CAD[cAdvisor] --> PROM[Prometheus]
    API -. métricas /metrics .-> PROM

    DOCKER[Containers Docker] --> ALLOY[Grafana Alloy]
    ALLOY --> LOKI[Loki]

    PROM --> GRAFANA[Grafana]
    LOKI --> GRAFANA
```

O Prometheus coleta métricas da infraestrutura por meio do cAdvisor.

O projeto também possui configuração para coleta de métricas da aplicação através do endpoint `/metrics`, que depende da instrumentação da aplicação.

O Loki é responsável pelo armazenamento dos logs, enquanto o Alloy realiza a coleta e o encaminhamento desses dados.

O Grafana centraliza as informações em dashboards.

## 6. Organização do repositório

```text
projeto_IDO/
├── .github/
│   └── workflows/
│       ├── ci.yml
│       ├── publish.yml
│       ├── rollback.yml
│       └── security.yml
│
├── app/
│   ├── routes/
│   ├── static/
│   ├── cache.py
│   ├── database.py
│   ├── init_db.py
│   ├── main.py
│   ├── models.py
│   └── schemas.py
│
├── observability/
│   ├── alloy/
│   ├── grafana/
│   ├── loki/
│   └── prometheus/
│
├── tests/
│   ├── test_main.py
│   └── test_reservas.py
│
├── Dockerfile
├── docker-compose.yml
├── docker-compose.homolog.yml
├── requirements.txt
└── README.md
```

## 7. Estratégia Git

O projeto utiliza branches curtas para desenvolvimento das funcionalidades.

As alterações são realizadas em branches específicas e posteriormente enviadas para a branch `main` por meio de Pull Requests.

Fluxo utilizado:

```text
Criação da branch
        ↓
Desenvolvimento
        ↓
Commit
        ↓
Push
        ↓
Pull Request
        ↓
CI + Testes + Segurança
        ↓
Revisão
        ↓
Merge na main
```

Esse processo ajuda a evitar alterações diretas na branch principal e permite validar o código antes da integração.

## 8. Pipeline de CI/CD e DevSecOps

O projeto utiliza GitHub Actions para automatizar validações, testes, segurança, criação da
