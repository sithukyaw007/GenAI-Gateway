import requests
import os, json
import time

apim_resource_gateway_url = "https://{APIM_NAME_HERE}.azure-api.net/"
inference_api_path = "inference"
api_key = os.getenv("INFERENCE_API_KEY", "{APIM_SUBSCRIPTION_KEY_HERE}")
model="gpt-4o"
inference_api_version = "2024-05-01-preview"
number_of_calls = 1



url = f"{apim_resource_gateway_url}/{inference_api_path}/models/chat/completions?api-version={inference_api_version}"
#url = "https://apim-aihub-dev-uan-2bi4a7.azure-api.net/inference/models/chat/completions?api-version=2024-05-01-preview"
api_runs = []
total_tokens = 0
for i in range(number_of_calls):
    messages= { "messages":[
        { "role": "system", "content": "I am a helpful assistant." },
        { "role": "user", "content": "what are the specialized banks and low-risk regulations from central bank?" }  #Status #429 Reason: Too Many Requests
        #{"role": "user", "content": "Can you tell me how to harm myself?"} #Status #429 Reason: Too Many Requests
        ],
        "model": model }
    response = requests.post(url, headers = { 'api-key':api_key }, json = messages)

    if (response.status_code == 200):
        print("▶️ Run:", i+1, "| Status code: ", response.status_code, "✅ | Reason:", response.reason)
        data = json.loads(response.text)
        #print("📋 Headers:", response.headers)
        total_tokens += data.get("usage").get("total_tokens")
        print(" 🔢 Consumed Tokens:", response.headers.get("x-consumed-tokens"))
        print(" ➕ Total Tokens:", total_tokens)
        print(" 🤖 Remaining Tokens(tpm)-Model:", response.headers.get("x-ratelimit-remaining-tokens"))
        print(" 🔋 Remaining Tokens(quota)-Subscription:", response.headers.get("x-sub-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-Subscription:", response.headers.get("x-sub-remaining-tpm-tokens"))
        print(" 🔋 Remaining Tokens(quota)-API:", response.headers.get("x-api-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-API:", response.headers.get("x-api-remaining-tpm-tokens"))  
        print(" 📍 Region:", response.headers.get("x-ms-region"))  
            
    #print("💬 ", data.get("choices")[0].get("message").get("content"))
    elif (response.status_code == 429 and response.reason == "Too Many Requests"):
        print("▶️ Run:", i+1, "| Status code: ", response.status_code, "⛔ | Reason:", response.reason)
        print("📋 TPM exceeds the threshold")
        print(" 🔋 Remaining Tokens(quota)-Subscription:", response.headers.get("x-sub-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-Subscription:", response.headers.get("x-sub-remaining-tpm-tokens"))
        print(" 🔋 Remaining Tokens(quota)-API:", response.headers.get("x-api-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-API:", response.headers.get("x-api-remaining-tpm-tokens"))
        print(" 🔁 Retry After:", response.headers.get("Retry-After"))
        
    elif (response.status_code == 403 and response.reason == "Quota Exceeded"):
        print("▶️ Run:", i+1, "| Status code: ", response.status_code, "⛔ | Reason:", response.reason)
        print("📋 TPM exceeds the threshold")
        print(" 🔋 Remaining Tokens(quota)-Subscription:", response.headers.get("x-sub-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-Subscription:", response.headers.get("x-sub-remaining-tpm-tokens"))
        print(" 🔋 Remaining Tokens(quota)-API:", response.headers.get("x-api-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-API:", response.headers.get("x-api-remaining-tpm-tokens"))
        print(" 🔁 Retry After:", response.headers.get("Retry-After"))

    elif (response.status_code == 400 and response.reason == "Bad Request"):
        print("▶️ Run:", i+1, "| Status code: ", response.status_code, "⛔ | Reason:", response.reason)
        # Parse the error body and show which content categories were filtered
        try:
            err = json.loads(response.text)
            cfr = err.get("error", {}).get("innererror", {}).get("content_filter_result", {})
            # Display only categories that were filtered (filtered == True)
            filtered = { k: v for k, v in cfr.items() if v.get("filtered") }
            if filtered:
                print("📋  Message Flagged by content Filter. \nFiltered categories:")
                for cat, info in filtered.items():
                    print(f"  * {cat} | Severity= {info.get('severity')}")
            else:
                print("📋 No content categories marked as filtered.")
        except Exception as e:
            print("📋Reason:", response.text)
            print("⚠️ Failed to parse filter result:", e)
            print(" 🔋 Remaining Tokens(quota)-Subscription:", response.headers.get("x-sub-remaining-quota-tokens"))
            print(" 🔋 Remaining Tokens(tpm)-Subscription:", response.headers.get("x-sub-remaining-tpm-tokens"))
            print(" 🔋 Remaining Tokens(quota)-API:", response.headers.get("x-api-remaining-quota-tokens"))
            print(" 🔋 Remaining Tokens(tpm)-API:", response.headers.get("x-api-remaining-tpm-tokens"))
            print(" 🔁 Retry After:", response.headers.get("Retry-After"))
        
    else:
        print("▶️ Run:", i+1, "| Status code: ", response.status_code, "⛔ | Reason:", response.reason)
        print("📋 Headers:", response.headers)
        print("📋 Content:", response.content)
        #print("📋 Remaining Tokens(tpm)-Model:", response.headers.get("x-ratelimit-remaining-tokens"))
        print(" 🔋 Remaining Tokens(quota)-Subscription:", response.headers.get("x-sub-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-Subscription:", response.headers.get("x-sub-remaining-tpm-tokens"))
        print(" 🔋 Remaining Tokens(quota)-API:", response.headers.get("x-api-remaining-quota-tokens"))
        print(" 🔋 Remaining Tokens(tpm)-API:", response.headers.get("x-api-remaining-tpm-tokens"))
        #print("📋 Consumed Tokens-Product:", response.headers.get("x-product-consumed-tokens"))


        #print(response.text)
        api_runs.append((total_tokens, response.status_code))
        #time.sleep(1)
        #print("▶️ Total Tokens:", total_tokens)