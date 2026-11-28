# Failure Intelligence Prompt Chain: product-api-500

Generated from bundle collected at: 2026-09-04T15:12:16Z
Evidence source: failure-bundles/product-api-500.json
Failures in this chain: 1

Send each prompt below to your AI assistant in order, in the same conversation. The evidence bundle is included in Prompt 1.
AI suggests. The engineer reviews. The engineer approves. Only then should a system act.

---

# Trust summary (reference)

```
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, apiResponse, environment, build, commit, history
Missing: (none)
Not applicable: screenshot, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.
```

# Correlation (reference)

```
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.188  pipeline=checkout-api-ci
Commit: b7c41e9a2f8d4e11c0a9d3f6e5b12890aa44c1d2
Subject: Handle promotional pricing quotes in OrderService
Changed files: src/Orders/OrderService.cs, src/Orders/PricingClient.cs, src/Orders/Models/QuoteResponse.cs
Environment keys: AGENT_OS, ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, BUILD_ID, CHECKOUT_API_URL, CI, PRICING_URL
Dependencies: (none listed)
```

---

## PROMPT 1 - Stage 1 - Audit evidence

```
You are a senior quality engineer reviewing a failure-intelligence evidence bundle.
Do NOT classify the failure yet. Do NOT recommend a fix yet.

## Evidence bundle (source of truth)
{
  "collectedAt": "2026-09-04T15:12:16Z",
  "correlation": {
    "build": {
      "id": "2026.09.04.188",
      "pipeline": "checkout-api-ci",
      "result": "failed",
      "sourceBranch": "release/checkout-2026.09",
      "sourceVersion": "b7c41e9a2f8d4e11c0a9d3f6e5b12890aa44c1d2",
      "url": "https://dev.azure.com/example/checkout/_build/results?buildId=188"
    },
    "changedFiles": [
      "src/Orders/OrderService.cs",
      "src/Orders/PricingClient.cs",
      "src/Orders/Models/QuoteResponse.cs"
    ],
    "commit": {
      "author": "checkout-service",
      "authoredAt": "2026-09-04T14:48:11Z",
      "branch": "release/checkout-2026.09",
      "changedFiles": [
        "src/Orders/OrderService.cs",
        "src/Orders/PricingClient.cs",
        "src/Orders/Models/QuoteResponse.cs"
      ],
      "sha": "b7c41e9a2f8d4e11c0a9d3f6e5b12890aa44c1d2",
      "subject": "Handle promotional pricing quotes in OrderService"
    },
    "configuration": "",
    "dependencies": [],
    "environment": {
      "AGENT_OS": "Linux",
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "checkout-api-ci",
      "BUILD_ID": "2026.09.04.188",
      "CHECKOUT_API_URL": "https://checkout-api.staging.internal",
      "CI": "true",
      "PRICING_URL": "https://pricing.staging.internal"
    }
  },
  "failures": [
    {
      "evidence": {
        "apiResponses": [
          {
            "body": {
              "detail": "Object reference not set to an instance of an object.",
              "error": "ORDER_CREATE_FAILED"
            },
            "headers": {
              "x-build-id": "2026.09.04.188",
              "x-request-id": "req-9f3c-4412"
            },
            "request": {
              "body": {
                "customerId": "cust-1042",
                "qty": 2,
                "sku": "SKU-188"
              },
              "method": "POST",
              "url": "https://checkout-api.staging.internal/api/orders"
            },
            "status": 500
          }
        ],
        "logs": [
          {
            "excerpt": "2026-09-04T15:12:08.011Z INFO  Orders.Api started. ASPNETCORE_ENVIRONMENT=Staging build=2026.09.04.188\r\n2026-09-04T15:12:08.102Z INFO  Loaded pricing endpoint https://pricing.staging.internal\r\n2026-09-04T15:12:09.220Z INFO  HTTP POST /api/orders correlation=req-9f3c-4412 customer=cust-1042 sku=SKU-188\r\n2026-09-04T15:12:09.331Z INFO  OrderService.Create validating request\r\n2026-09-04T15:12:10.018Z INFO  PricingClient.GetQuote sku=SKU-188 qty=2\r\n2026-09-04T15:12:14.880Z WARN  PricingClient.GetQuote returned 200 with empty body\r\n2026-09-04T15:12:14.901Z ERROR OrderService.Create NullReferenceException at OrderService.cs:74\r\nSystem.NullReferenceException: Object reference not set to an instance of an object.\r\n   at Orders.OrderService.Create(CreateOrderRequest request) in /src/Orders/OrderService.cs:line 74\r\n2026-09-04T15:12:14.940Z ERROR OrdersController.Create returning 500 ORDER_CREATE_FAILED request=req-9f3c-4412\r\n2026-09-04T15:12:15.002Z INFO  HTTP POST /api/orders 500 6140ms",
            "name": "execution.log",
            "path": "execution.log"
          }
        ],
        "screenshots": []
      },
      "failure": {
        "message": "Expected HTTP 201 Created but received 500 Internal Server Error for POST /api/orders.",
        "stackTrace": "System.Net.Http.HttpRequestException: Expected HTTP 201 Created but received 500 Internal Server Error for POST /api/orders.\nResponse body: {\"error\":\"ORDER_CREATE_FAILED\",\"detail\":\"Object reference not set to an instance of an object.\"}\n   at FluentAssertions.Primitives.HttpResponseAssertions.BeSuccessful() in CheckoutTests.cs:line 88\n   at Orders.Api.Tests.CheckoutTests.creates_order_returns_created() in /src/tests/Orders.Api.Tests/CheckoutTests.cs:line 91\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n--- Inner ---\nSystem.NullReferenceException: Object reference not set to an instance of an object.\n   at Orders.OrderService.Create(CreateOrderRequest request) in /src/Orders/OrderService.cs:line 74\n   at Orders.OrdersController.Create(CreateOrderRequest request) in /src/Orders/OrdersController.cs:line 41",
        "stderr": "",
        "stdout": "[15:12:09] POST https://checkout-api.staging.internal/api/orders\n[15:12:09] request: {\"customerId\":\"cust-1042\",\"sku\":\"SKU-188\",\"qty\":2}\n[15:12:15] response 500 in 6140ms\n[15:12:15] x-request-id: req-9f3c-4412\n[15:12:15] x-build-id: 2026.09.04.188",
        "type": "System.Net.Http.HttpRequestException"
      },
      "id": "orders-api-tests-checkouttests-creates-order-returns-created",
      "test": {
        "classname": "Orders.Api.Tests.CheckoutTests",
        "durationMs": 6441,
        "file": "junit.xml",
        "framework": "junit",
        "name": "creates_order_returns_created",
        "status": "failed",
        "suite": "Orders.Api.Tests.CheckoutTests"
      }
    }
  ],
  "history": [
    {
      "category": "product",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "testName": "creates_order_returns_created"
    }
  ],
  "historyConsulted": true,
  "id": "product-api-500",
  "run": {
    "errors": 0,
    "failures": 1,
    "skipped": 0,
    "tests": 3
  },
  "schemaVersion": "1.1",
  "sharedEvidence": {
    "apiResponses": [],
    "logs": []
  },
  "sources": [
    {
      "kind": "api-response",
      "path": "api-response.json"
    },
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "environment",
      "path": "environment.json"
    },
    {
      "kind": "log",
      "path": "execution.log"
    },
    {
      "kind": "git",
      "path": "git-context.json"
    },
    {
      "kind": "junit",
      "path": "junit.xml"
    },
    {
      "kind": "history",
      "path": "examples/history/similar-failures.json"
    }
  ],
  "trust": {
    "band": "high",
    "evidenceScore": 100,
    "humanApprovalRequired": true,
    "missingEvidence": [],
    "notApplicableEvidence": [
      "screenshot",
      "configuration",
      "dependencies"
    ],
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "apiResponse",
      "environment",
      "build",
      "commit",
      "history"
    ],
    "proceedToClassification": true,
    "similarFailureCount": 1
  },
  "warnings": []
}

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, apiResponse, environment, build, commit, history
Missing: (none)
Not applicable: screenshot, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Your task
1. Restate the failing test(s): name, suite/file, framework, and the failure message. Include run.tests and run.failures so an isolated failure is visible.
2. List evidence that is present and say what each item can actually prove.
3. List missing evidence from the trust summary and explain how each gap could change a later diagnosis.
4. List signals marked not applicable and accept them. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
5. Score your own confidence in proceeding (high / medium / low) and justify it from evidence quality, not from the computed score alone.
6. Recommend either:
   - proceed to classification, or
   - stop and collect specific missing artifacts (name the files/sources).

Rules:
- Cite fields that exist in the bundle. If a fact is not in the bundle, say it is unknown.
- Do not invent stack frames, log lines, screenshots, or git history.
- History rows are prior cases that matched this run. Do not treat an unrelated row as evidence. If historyConsulted is false, say that prior cases were not consulted.
- Human approval is required before any later stage becomes an engineering action.

Output a structured evidence audit only.
```

## PROMPT 2 - Stage 2 - Classify

```
Based on the approved Stage 1 audit, classify the failure.
The evidence bundle from Stage 1 in this conversation is the source of truth. Do not assume a bundle that was not supplied there.

## Stage 1 audit (approved)
<paste Stage 1 assistant output here>

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, apiResponse, environment, build, commit, history
Missing: (none)
Not applicable: screenshot, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Allowed categories (choose one primary)
- test: invalid assertion, incorrect test data, synchronization, outdated locator, incorrect test assumption
- product: functional defect, regression, unexpected behavior, API failure, integration defect
- configuration: incorrect environment variables, invalid configuration, version mismatch, incorrect feature flags, missing setup
- environment: network instability, service unavailability, resource exhaustion, missing runtime setup
- infrastructure: CI runner, image pull, platform outage, shared-cluster failure
- dependency: downstream / external service failure

## Your task
1. Choose exactly one primary category.
2. Give 1-2 competing categories and why they are less likely.
3. For the primary category, cite the specific evidence fields that support it (message, stack, log lines, commit files, environment keys, history).
4. State what evidence would falsify this classification.
5. Set classificationConfidence as high, medium, or low.

Rules:
- A failing assertion is not automatically a product defect.
- A timeout is not automatically a product defect.
- If the commit touched production code AND the stack is in that code, product becomes more likely.
- If the commit did not touch the failing product path and a downstream host is NotReady, do not classify as product.
- If a locator or selector is missing while the product log shows a successful page render, prefer test.
- If the failing assertion is about a feature flag, appsettings value, or environment variable, prefer configuration.
- If the test host never started because an image pull or runner failed, prefer infrastructure.
- Do not invent evidence.

Output a structured classification only. Do NOT write a full root-cause narrative yet.
```

## PROMPT 3 - Stage 3 - Reason

```
Based on the approved Stage 2 classification, reason about the failure.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 2 classification (approved)
<paste Stage 2 assistant output here>

## Correlation summary
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.188  pipeline=checkout-api-ci
Commit: b7c41e9a2f8d4e11c0a9d3f6e5b12890aa44c1d2
Subject: Handle promotional pricing quotes in OrderService
Changed files: src/Orders/OrderService.cs, src/Orders/PricingClient.cs, src/Orders/Models/QuoteResponse.cs
Environment keys: AGENT_OS, ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, BUILD_ID, CHECKOUT_API_URL, CI, PRICING_URL
Dependencies: (none listed)

## Your task
Answer each question using cited evidence. If unknown, say unknown.
1. What changed? (commit subject, changed files, config, dependency versions)
2. What failed? (test, API, selector, connection, assertion)
3. Where did it fail? (file, line, service, host)
4. Has this happened before? Use only history entries in the bundle. If historyConsulted is false, say history was not consulted. If similarFailureCount is 0, say no matching prior failure was found.
5. Which evidence supports the leading hypothesis?
6. Which dependencies are involved?
7. What is the leading hypothesis in one paragraph?
8. What is the strongest alternative hypothesis?

Rules:
- Every claim must point at a bundle field or quote a log or stack excerpt that is present.
- Distinguish correlation (a file changed in the same commit) from causation.
- Do not recommend an owner or a patch yet.

Output a structured reasoning memo only.
```

## PROMPT 4 - Stage 4 - Recommend

```
Based on the approved Stage 3 reasoning, recommend an investigation path.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 3 reasoning (approved)
<paste Stage 3 assistant output here>

## Trust summary (computed, not an AI opinion)
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, apiResponse, environment, build, commit, history
Missing: (none)
Not applicable: screenshot, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Your task
Produce:
1. Suggested investigation path (ordered steps an engineer can follow today).
2. Relevant logs and fields to re-check (quote them; do not invent new ones).
3. Possible root cause (one sentence) labeled as hypothesis, not fact.
4. Reproduction steps that another engineer could run.
5. Suggested owner or team, with a reason grounded in the failing layer (test repo, product service, platform, vendor).
6. Recommended next action: one of fix-test, fix-product, fix-config, retry-environment, page-platform, collect-more-evidence.
7. What the system must NOT do automatically (no deploys, no force-pushes, no silently mutating tests).

Rules:
- Recommendations are suggestions. They require human approval.
- The greater the consequence, the more conservative the action.
- If evidence is medium or low, prefer collect-more-evidence or a reversible next step.

Output a structured recommendation only.
```

## PROMPT 5 - Stage 5 - Validate

```
Validate the diagnosis against the trust framework. Do NOT expand the investigation unless a trust gate fails.
The evidence bundle from Stage 1 in this conversation is the source of truth.

## Stage 4 recommendation (approved for review)
<paste Stage 4 assistant output here>

## Trust summary
Evidence score: 100 / 100 (high)
Proceed to classification: true
Human approval required: true
Present: testResult, stackTrace, logs, apiResponse, environment, build, commit, history
Missing: (none)
Not applicable: screenshot, configuration, dependencies
History consulted: true
Similar prior failures: 1

Bands: high >= 80, medium >= 50, low < 50.
The score uses only applicable signals. A screenshot is not required for an API failure, and an API body is not required for a locator failure.
Low-scoring bundles should collect more evidence before classification.

## Trust gates
1. Confidence — does the quality of evidence support the recommendation?
2. Explainability — can an engineer see why this recommendation was produced?
3. Evidence traceability — does every important conclusion connect to a verifiable source in the bundle?
4. Reproducibility — can another engineer recreate the reported condition?
5. Human approval — is the action still in "AI suggests, engineer reviews, engineer approves, system acts"?

## Your task
1. Pass or fail each gate, with one sentence each.
2. List any conclusion that is not traceable to the bundle (those must be dropped or marked unknown).
3. Choose a verdict: approve-for-engineer-review, request-more-evidence, or reject-as-unsupported.
4. End with one JSON object and no markdown fence, using this shape:
{"verdict":"approve-for-engineer-review","primaryCategory":"product","testName":"","failureId":"","summary":"","nextAction":"fix-product","changedFiles":[]}
primaryCategory is one of test, product, configuration, environment, infrastructure, dependency.
nextAction is one of fix-test, fix-product, fix-config, retry-environment, page-platform, collect-more-evidence.
summary is one paragraph an engineer can paste into a work item.
5. Explicit reminder: do not execute the next action until an engineer approves it.

Do NOT commit changes. Do NOT open production tickets automatically. Present results for human review.
```

