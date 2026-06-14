"""Azure Functions entry points.

Slice 1 ships only a heartbeat trigger so the platform wiring (timer, App Insights,
managed identity) can be verified end-to-end. The polling state machine arrives in
slice 3 (#1204).
"""

import logging
import os
from datetime import UTC, datetime

import azure.functions as func

app = func.FunctionApp()


@app.function_name(name="heartbeat")
@app.timer_trigger(
    schedule="*/60 * * * * *",
    arg_name="timer",
    run_on_startup=False,
    use_monitor=True,
)
def heartbeat(timer: func.TimerRequest) -> None:
    logging.info(
        "[ORCH:heartbeat] tick at %s, environment=%s, key_vault_uri=%s",
        datetime.now(UTC).isoformat(),
        os.environ.get("ENVIRONMENT", "unset"),
        os.environ.get("KEY_VAULT_URI", "unset"),
    )
