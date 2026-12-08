from prometheus_client import Counter, Histogram


http_requests_total = Counter(
    "http_requests_total",
    "Total de requisições HTTP",
    ["method", "path", "status"]
)

http_request_duration_seconds = Histogram(
    "http_request_duration_seconds",
    "Tempo de resposta das requisições HTTP",
    ["method", "path"]
)

reservas_criadas_total = Counter(
    "reservas_criadas_total",
    "Total de reservas criadas"
)

reservas_canceladas_total = Counter(
    "reservas_canceladas_total",
    "Total de reservas canceladas"
)

reservas_rejeitadas_total = Counter(
    "reservas_rejeitadas_total",
    "Total de reservas rejeitadas"
)

conflitos_reserva_total = Counter(
    "conflitos_reserva_total",
    "Total de conflitos de reserva"
)