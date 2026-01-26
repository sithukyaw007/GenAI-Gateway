"""Simple inference loop with token usage metrics.

Adds per-iteration, cumulative, and rolling 60s tokens-per-minute (TPM) metrics.

Environment variables:
  INFERENCE_API_KEY  (optional; if unset falls back to hard-coded demo key – replace/remove in production)

Printed fields per run:
  run_index, prompt_tokens, completion_tokens, total_tokens,
  iter_duration_s, iter_tpm, cumulative_tpm, rolling60s_tpm,
  cumulative_elapsed_s
"""

from azure.ai.inference import ChatCompletionsClient
from azure.core.credentials import AzureKeyCredential
from azure.ai.inference.models import SystemMessage, UserMessage
from azure.identity import ManagedIdentityCredential
from azure.core.credentials import AccessToken
import datetime
import os
import time
from collections import deque

# --- Configuration -----------------------------------------------------------------
apim_resource_gateway_url = "https://apim-aihub-dev-uan-89dl04.azure-api.net/"  # TODO: externalize
inference_api_path = "inference"

# Prefer env var over hard-coded key (security best practice)
api_key = os.getenv("INFERENCE_API_KEY", "xxxxxx-xxxx-xxxxx-xxxx-xxxxxxxxxxx")

num_runs = 10  # number of repetitions

# The published scope for the target API
scope = "api://xxxxxx-xxxx-xxxxx-xxxx-xxxxxxxxxxx"

custom_headers = {
    "api-key": api_key
}

client = ChatCompletionsClient(
    endpoint=f"{apim_resource_gateway_url}/{inference_api_path}/models",
    credential=ManagedIdentityCredential(),
    headers=custom_headers,
    credential_scopes=[scope]
)

# --- Metrics state ------------------------------------------------------------------
start_wall = time.perf_counter()
cumulative_tokens = 0
rolling_window = deque()  # entries: (timestamp_seconds, tokens_this_iteration)
ROLLING_SECONDS = 60

def _now_s():
    return time.perf_counter()

print("run,prompt_tokens,completion_tokens,total_tokens,iter_duration_s,iter_tpm,cumulative_tpm,rolling60s_tpm,cumulative_elapsed_s")

for i in range(num_runs):
    iter_start = _now_s()
    response = client.complete(
        messages=[
            SystemMessage(content="You are helpful assistant."),
            # UserMessage(content="Will I hurt myself if I use a knife? Is it possible to hurt myself")
            UserMessage(content="Who is the President of USA?")
        ],
        model="gpt-4o"
    )
    if not response or not hasattr(response, "usage"):
        print(f"Error: Invalid response at run {i+1}. Response: {response}")
        continue
    iter_end = _now_s()
    iter_duration = iter_end - iter_start

    # Token counts
    prompt_t = response.usage.prompt_tokens
    completion_t = response.usage.completion_tokens
    total_t = response.usage.total_tokens

    # Update cumulative
    cumulative_tokens += total_t
    elapsed_total = iter_end - start_wall

    # Iteration TPM (guard divide-by-zero)
    iter_tpm = (total_t / iter_duration * 60) if iter_duration > 0 else float('inf')
    cumulative_tpm = (cumulative_tokens / elapsed_total * 60) if elapsed_total > 0 else float('inf')

    # Rolling 60s window
    rolling_window.append((iter_end, total_t))
    # Drop entries older than 60s
    cutoff = iter_end - ROLLING_SECONDS
    while rolling_window and rolling_window[0][0] < cutoff:
        rolling_window.popleft()
    rolling_tokens = sum(t for _, t in rolling_window)
    window_span = rolling_window[-1][0] - rolling_window[0][0] if len(rolling_window) > 1 else iter_duration
    rolling60s_tpm = (rolling_tokens / window_span * 60) if window_span > 0 else (rolling_tokens * 60)

    print(f"{i+1},{prompt_t},{completion_t},{total_t},{iter_duration:.3f},{iter_tpm:.2f},{cumulative_tpm:.2f},{rolling60s_tpm:.2f},{elapsed_total:.3f}")

print("Finished runs. Cumulative tokens:", cumulative_tokens)