"""Kill-switch automático de orçamento do FishID Studio (Google Cloud).

Acionado via Pub/Sub pelo GCP Billing Budget.
Quando o gasto acumulado (costAmount) atinge ou ultrapassa o limite configurado
(ex.: R$ 10,00), desvincula automaticamente o faturamento do projeto para
interromper imediatamente todos os serviços cobráveis.
"""
from __future__ import annotations

import base64
import json
import logging
import os

import functions_framework
from googleapiclient import discovery

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)


def _disable_billing(project_id: str) -> None:
    billing = discovery.build("cloudbilling", "v1", cache_discovery=False)
    project_name = f"projects/{project_id}"
    info = billing.projects().getBillingInfo(name=project_name).execute()
    if not info.get("billingEnabled"):
        logger.info("Faturamento já está desativado para %s.", project_name)
        return

    billing.projects().updateBillingInfo(
        name=project_name,
        body={"billingAccountName": ""},
    ).execute()
    logger.warning("KILL-SWITCH ACIONADO: faturamento desativado para %s.", project_name)


@functions_framework.cloud_event
def stop_billing(cloud_event) -> None:
    project_id = os.environ["GCP_PROJECT_ID"]
    dry_run = os.getenv("KILL_SWITCH_DRY_RUN", "false").lower() == "true"

    raw_data = cloud_event.data["message"]["data"]
    payload = json.loads(base64.b64decode(raw_data).decode("utf-8"))

    cost_amount = float(payload.get("costAmount", 0.0))
    budget_amount = float(payload.get("budgetAmount", 0.0))
    currency = payload.get("currencyCode", "BRL")

    logger.info(
        "Alerta de orçamento recebido: gasto=%.2f %s / limite=%.2f %s (projeto=%s)",
        cost_amount,
        currency,
        budget_amount,
        currency,
        project_id,
    )

    if budget_amount <= 0 or cost_amount < budget_amount:
        logger.info("Gasto ainda abaixo do limite. Nenhuma ação necessária.")
        return

    if dry_run:
        logger.warning(
            "[DRY-RUN] Limite atingido (%.2f >= %.2f %s), mas KILL_SWITCH_DRY_RUN=true.",
            cost_amount,
            budget_amount,
            currency,
        )
        return

    _disable_billing(project_id)
