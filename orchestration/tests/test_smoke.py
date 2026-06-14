"""Smoke test: the Function App module imports cleanly with its declared deps."""

import importlib.util
import pathlib


def test_function_app_module_importable() -> None:
    func_app_path = (
        pathlib.Path(__file__).resolve().parent.parent / "azure-function" / "function_app.py"
    )
    spec = importlib.util.spec_from_file_location("function_app", func_app_path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    assert hasattr(module, "app"), "Function App missing top-level 'app' FunctionApp instance"
    assert hasattr(module, "heartbeat"), "heartbeat trigger not registered"
