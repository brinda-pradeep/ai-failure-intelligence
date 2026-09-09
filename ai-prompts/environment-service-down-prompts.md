# Failure Intelligence Prompt Chain: environment-service-down

Generated: 2026-09-05 20:57:26
Evidence source: C:\GitHub_Repos\ai-failure-intelligence\failure-bundles\environment-service-down.json
Failures in this chain: 1

Send each prompt below to your AI assistant **in order**, reviewing output before proceeding.
AI suggests. The engineer reviews. The engineer approves. Only then should a system act.

---

# Trust summary (reference)

```
Evidence score: 83 / 100 (high)
Proceed to classification: True
Human approval required: true
Present: testResult, stackTrace, logs, environment, build, commit, dependencies, history
Missing: screenshot, apiResponse, configuration

Bands: high >= 80, medium >= 50, low < 50.
Low-scoring bundles should collect more evidence before classification.
```

# Correlation (reference)

```
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.019  pipeline=payments-api-ci
Commit: aa1199bbccddeeff0011223344556677889900aa
Subject: Bump OpenTelemetry exporter version (no payment logic changes)
Changed files: src/Payments.Api/Payments.Api.csproj, Directory.Packages.props
Environment keys: ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, CI, CLUSTER, MAINTENANCE_WINDOW, PAYMENT_URL, BUILD_ID
Dependencies:
  - payment-svc status=NotReady ImagePullBackOff during shared-cluster maintenance window
  - payments-api status=Ready 
```

---

## PROMPT 1 - Stage 1 - Audit evidence

```
You are a senior quality engineer reviewing a failure-intelligence evidence bundle.
Do NOT classify the failure yet. Do NOT recommend a fix yet.

## Evidence bundle (source of truth)
{
  "failures": [
    {
      "failure": {
        "stdout": "",
        "message": "A connection attempt failed because the connected party did not properly respond after a period of time. payment-svc:8080",
        "stderr": "curl: (28) Connection timed out after 30000 ms to payment-svc:8080\nNo HTTP status received.",
        "stackTrace": "System.Net.Http.HttpRequestException: A connection attempt failed because the connected party did not properly respond after a period of time (payment-svc:8080).\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n   at Payments.Api.Tests.AuthorizationTests.authorizes_payment() in /src/tests/Payments.Api.Tests/AuthorizationTests.cs:line 55\n---\nSystem.Net.Sockets.SocketException: Connection timed out\n   at System.Net.Sockets.Socket.Connect(EndPoint remoteEP)",
        "type": "System.Net.Http.HttpRequestException"
      },
      "evidence": {
        "screenshots": [],
        "logs": [
          {
            "excerpt": "2026-09-04T02:10:44.000Z INFO  payments-api started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T02:10:44.200Z INFO  PAYMENT_URL=http://payment-svc:8080\r\n2026-09-04T02:10:45.011Z INFO  HTTP POST /api/payments/authorize\r\n2026-09-04T02:10:45.040Z INFO  Forwarding to payment-svc:8080/authorize\r\n2026-09-04T02:11:15.040Z ERROR HttpRequestException connection timed out payment-svc:8080\r\n2026-09-04T02:11:15.050Z WARN  Cluster event: node payment-svc-2 NotReady (image pull backoff during platform window)\r\n2026-09-04T02:11:15.060Z INFO  No application exception in payments-api. Downstream TCP never established.",
            "path": "execution.log",
            "name": "execution.log"
          }
        ],
        "apiResponses": []
      },
      "id": "authorizes-payment",
      "test": {
        "framework": "junit",
        "name": "authorizes_payment",
        "status": "failed",
        "suite": "Payments.Api.Tests.AuthorizationTests",
        "durationMs": 30990,
        "classname": "Payments.Api.Tests.AuthorizationTests",
        "file": "junit.xml"
      }
    }
  ],
  "id": "environment-service-down",
  "correlation": {
    "commit": {
      "branch": "main",
      "sha": "aa1199bbccddeeff0011223344556677889900aa",
      "author": "payments-api",
      "changedFiles": [
        "src/Payments.Api/Payments.Api.csproj",
        "Directory.Packages.props"
      ],
      "subject": "Bump OpenTelemetry exporter version (no payment logic changes)",
      "authoredAt": "2026-09-01T11:00:00Z"
    },
    "build": {
      "sourceVersion": "aa1199bbccddeeff0011223344556677889900aa",
      "result": "failed",
      "sourceBranch": "main",
      "id": "2026.09.04.019",
      "pipeline": "payments-api-ci"
    },
    "configuration": "",
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "payments-api-ci",
      "CI": "true",
      "CLUSTER": "staging-eastus-shared",
      "MAINTENANCE_WINDOW": "2026-09-04T02:00:00Z/2026-09-04T04:00:00Z",
      "PAYMENT_URL": "http://payment-svc:8080",
      "BUILD_ID": "2026.09.04.019"
    },
    "changedFiles": [
      "src/Payments.Api/Payments.Api.csproj",
      "Directory.Packages.props"
    ],
    "dependencies": [
      {
        "endpoint": "http://payment-svc:8080",
        "name": "payment-svc",
        "status": "NotReady",
        "reason": "ImagePullBackOff during shared-cluster maintenance window"
      },
      {
        "endpoint": "http://payments-api:80",
        "name": "payments-api",
        "status": "Ready"
      }
    ]
  },
  "trust": {
    "missingEvidence": [
      "screenshot",
      "apiResponse",
      "configuration"
    ],
    "band": "high",
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "build",
      "commit",
      "dependencies",
      "history"
    ],
    "evidenceScore": 83,
    "proceedToClassification": true,
    "humanApprovalRequired": true
  },
  "history": [
    {
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "category": "product",
      "testName": "creates_order_returns_created",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z"
    },
    {
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "category": "test",
      "testName": "submits_checkout_order",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z"
    },
    {
      "summary": "Tcp connection timeout to payment-svc:8080 in the shared staging cluster during a platform maintenance window.",
      "id": "hist-2026-06-18-payment-timeout",
      "resolution": "No product change. Staging payment stub was restarted. Same commit passed on the next pipeline run.",
      "category": "environment",
      "testName": "authorizes_payment",
      "changedFiles": [],
      "date": "2026-06-18T22:41:00Z"
    }
  ],
  "collectedAt": "2026-09-06T00:57:26.1984741Z",
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "dependency",
      "path": "dependencies.json"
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
  "schemaVersion": "1.0"
}

## Trust summary (computed, not an AI opinion)
Evidence score: 83 / 100 (high)
Proceed to classification: True
Human approval required: true
Present: testResult, stackTrace, logs, environment, build, commit, dependencies, history
Missing: screenshot, apiResponse, configuration

Bands: high >= 80, medium >= 50, low < 50.
Low-scoring bundles should collect more evidence before classification.

## Your task
1. Restate the failing test(s): name, suite/file, framework, and the failure message.
2. List evidence that is present and say what each item can actually prove.
3. List missing evidence from the trust summary and explain how each gap could change a later diagnosis.
4. Score your own confidence in proceeding (high / medium / low) and justify it from evidence quality, not from the computed score alone.
5. Recommend either:
   - proceed to classification, or
   - stop and collect specific missing artifacts (name the files/sources).

Rules:
- Cite fields that exist in the bundle. If a fact is not in the bundle, say it is unknown.
- Do not invent stack frames, log lines, screenshots, or git history.
- Human approval is required before any later stage becomes an engineering action.

Output a structured evidence audit only.
```

## PROMPT 2 - Stage 2 - Classify

```
Based on the approved Stage 1 audit, classify the failure.

## Stage 1 audit (approved)
<paste Stage 1 assistant output here>

## Evidence bundle (source of truth)
{
  "failures": [
    {
      "failure": {
        "stdout": "",
        "message": "A connection attempt failed because the connected party did not properly respond after a period of time. payment-svc:8080",
        "stderr": "curl: (28) Connection timed out after 30000 ms to payment-svc:8080\nNo HTTP status received.",
        "stackTrace": "System.Net.Http.HttpRequestException: A connection attempt failed because the connected party did not properly respond after a period of time (payment-svc:8080).\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n   at Payments.Api.Tests.AuthorizationTests.authorizes_payment() in /src/tests/Payments.Api.Tests/AuthorizationTests.cs:line 55\n---\nSystem.Net.Sockets.SocketException: Connection timed out\n   at System.Net.Sockets.Socket.Connect(EndPoint remoteEP)",
        "type": "System.Net.Http.HttpRequestException"
      },
      "evidence": {
        "screenshots": [],
        "logs": [
          {
            "excerpt": "2026-09-04T02:10:44.000Z INFO  payments-api started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T02:10:44.200Z INFO  PAYMENT_URL=http://payment-svc:8080\r\n2026-09-04T02:10:45.011Z INFO  HTTP POST /api/payments/authorize\r\n2026-09-04T02:10:45.040Z INFO  Forwarding to payment-svc:8080/authorize\r\n2026-09-04T02:11:15.040Z ERROR HttpRequestException connection timed out payment-svc:8080\r\n2026-09-04T02:11:15.050Z WARN  Cluster event: node payment-svc-2 NotReady (image pull backoff during platform window)\r\n2026-09-04T02:11:15.060Z INFO  No application exception in payments-api. Downstream TCP never established.",
            "path": "execution.log",
            "name": "execution.log"
          }
        ],
        "apiResponses": []
      },
      "id": "authorizes-payment",
      "test": {
        "framework": "junit",
        "name": "authorizes_payment",
        "status": "failed",
        "suite": "Payments.Api.Tests.AuthorizationTests",
        "durationMs": 30990,
        "classname": "Payments.Api.Tests.AuthorizationTests",
        "file": "junit.xml"
      }
    }
  ],
  "id": "environment-service-down",
  "correlation": {
    "commit": {
      "branch": "main",
      "sha": "aa1199bbccddeeff0011223344556677889900aa",
      "author": "payments-api",
      "changedFiles": [
        "src/Payments.Api/Payments.Api.csproj",
        "Directory.Packages.props"
      ],
      "subject": "Bump OpenTelemetry exporter version (no payment logic changes)",
      "authoredAt": "2026-09-01T11:00:00Z"
    },
    "build": {
      "sourceVersion": "aa1199bbccddeeff0011223344556677889900aa",
      "result": "failed",
      "sourceBranch": "main",
      "id": "2026.09.04.019",
      "pipeline": "payments-api-ci"
    },
    "configuration": "",
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "payments-api-ci",
      "CI": "true",
      "CLUSTER": "staging-eastus-shared",
      "MAINTENANCE_WINDOW": "2026-09-04T02:00:00Z/2026-09-04T04:00:00Z",
      "PAYMENT_URL": "http://payment-svc:8080",
      "BUILD_ID": "2026.09.04.019"
    },
    "changedFiles": [
      "src/Payments.Api/Payments.Api.csproj",
      "Directory.Packages.props"
    ],
    "dependencies": [
      {
        "endpoint": "http://payment-svc:8080",
        "name": "payment-svc",
        "status": "NotReady",
        "reason": "ImagePullBackOff during shared-cluster maintenance window"
      },
      {
        "endpoint": "http://payments-api:80",
        "name": "payments-api",
        "status": "Ready"
      }
    ]
  },
  "trust": {
    "missingEvidence": [
      "screenshot",
      "apiResponse",
      "configuration"
    ],
    "band": "high",
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "build",
      "commit",
      "dependencies",
      "history"
    ],
    "evidenceScore": 83,
    "proceedToClassification": true,
    "humanApprovalRequired": true
  },
  "history": [
    {
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "category": "product",
      "testName": "creates_order_returns_created",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z"
    },
    {
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "category": "test",
      "testName": "submits_checkout_order",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z"
    },
    {
      "summary": "Tcp connection timeout to payment-svc:8080 in the shared staging cluster during a platform maintenance window.",
      "id": "hist-2026-06-18-payment-timeout",
      "resolution": "No product change. Staging payment stub was restarted. Same commit passed on the next pipeline run.",
      "category": "environment",
      "testName": "authorizes_payment",
      "changedFiles": [],
      "date": "2026-06-18T22:41:00Z"
    }
  ],
  "collectedAt": "2026-09-06T00:57:26.1984741Z",
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "dependency",
      "path": "dependencies.json"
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
  "schemaVersion": "1.0"
}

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
- If a locator/selector is missing while the product log shows a successful page render, prefer test.
- Do not invent evidence.

Output a structured classification only. Do NOT write a full root-cause narrative yet.
```

## PROMPT 3 - Stage 3 - Reason

```
Based on the approved Stage 2 classification, reason about the failure.

## Stage 2 classification (approved)
<paste Stage 2 assistant output here>

## Evidence bundle (source of truth)
{
  "failures": [
    {
      "failure": {
        "stdout": "",
        "message": "A connection attempt failed because the connected party did not properly respond after a period of time. payment-svc:8080",
        "stderr": "curl: (28) Connection timed out after 30000 ms to payment-svc:8080\nNo HTTP status received.",
        "stackTrace": "System.Net.Http.HttpRequestException: A connection attempt failed because the connected party did not properly respond after a period of time (payment-svc:8080).\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n   at Payments.Api.Tests.AuthorizationTests.authorizes_payment() in /src/tests/Payments.Api.Tests/AuthorizationTests.cs:line 55\n---\nSystem.Net.Sockets.SocketException: Connection timed out\n   at System.Net.Sockets.Socket.Connect(EndPoint remoteEP)",
        "type": "System.Net.Http.HttpRequestException"
      },
      "evidence": {
        "screenshots": [],
        "logs": [
          {
            "excerpt": "2026-09-04T02:10:44.000Z INFO  payments-api started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T02:10:44.200Z INFO  PAYMENT_URL=http://payment-svc:8080\r\n2026-09-04T02:10:45.011Z INFO  HTTP POST /api/payments/authorize\r\n2026-09-04T02:10:45.040Z INFO  Forwarding to payment-svc:8080/authorize\r\n2026-09-04T02:11:15.040Z ERROR HttpRequestException connection timed out payment-svc:8080\r\n2026-09-04T02:11:15.050Z WARN  Cluster event: node payment-svc-2 NotReady (image pull backoff during platform window)\r\n2026-09-04T02:11:15.060Z INFO  No application exception in payments-api. Downstream TCP never established.",
            "path": "execution.log",
            "name": "execution.log"
          }
        ],
        "apiResponses": []
      },
      "id": "authorizes-payment",
      "test": {
        "framework": "junit",
        "name": "authorizes_payment",
        "status": "failed",
        "suite": "Payments.Api.Tests.AuthorizationTests",
        "durationMs": 30990,
        "classname": "Payments.Api.Tests.AuthorizationTests",
        "file": "junit.xml"
      }
    }
  ],
  "id": "environment-service-down",
  "correlation": {
    "commit": {
      "branch": "main",
      "sha": "aa1199bbccddeeff0011223344556677889900aa",
      "author": "payments-api",
      "changedFiles": [
        "src/Payments.Api/Payments.Api.csproj",
        "Directory.Packages.props"
      ],
      "subject": "Bump OpenTelemetry exporter version (no payment logic changes)",
      "authoredAt": "2026-09-01T11:00:00Z"
    },
    "build": {
      "sourceVersion": "aa1199bbccddeeff0011223344556677889900aa",
      "result": "failed",
      "sourceBranch": "main",
      "id": "2026.09.04.019",
      "pipeline": "payments-api-ci"
    },
    "configuration": "",
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "payments-api-ci",
      "CI": "true",
      "CLUSTER": "staging-eastus-shared",
      "MAINTENANCE_WINDOW": "2026-09-04T02:00:00Z/2026-09-04T04:00:00Z",
      "PAYMENT_URL": "http://payment-svc:8080",
      "BUILD_ID": "2026.09.04.019"
    },
    "changedFiles": [
      "src/Payments.Api/Payments.Api.csproj",
      "Directory.Packages.props"
    ],
    "dependencies": [
      {
        "endpoint": "http://payment-svc:8080",
        "name": "payment-svc",
        "status": "NotReady",
        "reason": "ImagePullBackOff during shared-cluster maintenance window"
      },
      {
        "endpoint": "http://payments-api:80",
        "name": "payments-api",
        "status": "Ready"
      }
    ]
  },
  "trust": {
    "missingEvidence": [
      "screenshot",
      "apiResponse",
      "configuration"
    ],
    "band": "high",
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "build",
      "commit",
      "dependencies",
      "history"
    ],
    "evidenceScore": 83,
    "proceedToClassification": true,
    "humanApprovalRequired": true
  },
  "history": [
    {
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "category": "product",
      "testName": "creates_order_returns_created",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z"
    },
    {
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "category": "test",
      "testName": "submits_checkout_order",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z"
    },
    {
      "summary": "Tcp connection timeout to payment-svc:8080 in the shared staging cluster during a platform maintenance window.",
      "id": "hist-2026-06-18-payment-timeout",
      "resolution": "No product change. Staging payment stub was restarted. Same commit passed on the next pipeline run.",
      "category": "environment",
      "testName": "authorizes_payment",
      "changedFiles": [],
      "date": "2026-06-18T22:41:00Z"
    }
  ],
  "collectedAt": "2026-09-06T00:57:26.1984741Z",
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "dependency",
      "path": "dependencies.json"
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
  "schemaVersion": "1.0"
}

## Correlation summary
Test -> Build -> Commit -> Environment -> Dependency -> Failure

Build: 2026.09.04.019  pipeline=payments-api-ci
Commit: aa1199bbccddeeff0011223344556677889900aa
Subject: Bump OpenTelemetry exporter version (no payment logic changes)
Changed files: src/Payments.Api/Payments.Api.csproj, Directory.Packages.props
Environment keys: ASPNETCORE_ENVIRONMENT, BUILD_DEFINITION, CI, CLUSTER, MAINTENANCE_WINDOW, PAYMENT_URL, BUILD_ID
Dependencies:
  - payment-svc status=NotReady ImagePullBackOff during shared-cluster maintenance window
  - payments-api status=Ready 

## Your task
Answer each question using cited evidence. If unknown, say unknown.
1. What changed? (commit subject, changed files, config, dependency versions)
2. What failed? (test, API, selector, connection, assertion)
3. Where did it fail? (file, line, service, host)
4. Has this happened before? (compare with history entries; note similarities and differences)
5. Which evidence supports the leading hypothesis?
6. Which dependencies are involved?
7. What is the leading hypothesis in one paragraph?
8. What is the strongest alternative hypothesis?

Rules:
- Every claim must point at a bundle field or quote a log/stack excerpt that is present.
- Distinguish correlation (file changed in the same commit) from causation.
- Do not recommend an owner or a patch yet.

Output a structured reasoning memo only.
```

## PROMPT 4 - Stage 4 - Recommend

```
Based on the approved Stage 3 reasoning, recommend an investigation path.

## Stage 3 reasoning (approved)
<paste Stage 3 assistant output here>

## Evidence bundle (source of truth)
{
  "failures": [
    {
      "failure": {
        "stdout": "",
        "message": "A connection attempt failed because the connected party did not properly respond after a period of time. payment-svc:8080",
        "stderr": "curl: (28) Connection timed out after 30000 ms to payment-svc:8080\nNo HTTP status received.",
        "stackTrace": "System.Net.Http.HttpRequestException: A connection attempt failed because the connected party did not properly respond after a period of time (payment-svc:8080).\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n   at Payments.Api.Tests.AuthorizationTests.authorizes_payment() in /src/tests/Payments.Api.Tests/AuthorizationTests.cs:line 55\n---\nSystem.Net.Sockets.SocketException: Connection timed out\n   at System.Net.Sockets.Socket.Connect(EndPoint remoteEP)",
        "type": "System.Net.Http.HttpRequestException"
      },
      "evidence": {
        "screenshots": [],
        "logs": [
          {
            "excerpt": "2026-09-04T02:10:44.000Z INFO  payments-api started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T02:10:44.200Z INFO  PAYMENT_URL=http://payment-svc:8080\r\n2026-09-04T02:10:45.011Z INFO  HTTP POST /api/payments/authorize\r\n2026-09-04T02:10:45.040Z INFO  Forwarding to payment-svc:8080/authorize\r\n2026-09-04T02:11:15.040Z ERROR HttpRequestException connection timed out payment-svc:8080\r\n2026-09-04T02:11:15.050Z WARN  Cluster event: node payment-svc-2 NotReady (image pull backoff during platform window)\r\n2026-09-04T02:11:15.060Z INFO  No application exception in payments-api. Downstream TCP never established.",
            "path": "execution.log",
            "name": "execution.log"
          }
        ],
        "apiResponses": []
      },
      "id": "authorizes-payment",
      "test": {
        "framework": "junit",
        "name": "authorizes_payment",
        "status": "failed",
        "suite": "Payments.Api.Tests.AuthorizationTests",
        "durationMs": 30990,
        "classname": "Payments.Api.Tests.AuthorizationTests",
        "file": "junit.xml"
      }
    }
  ],
  "id": "environment-service-down",
  "correlation": {
    "commit": {
      "branch": "main",
      "sha": "aa1199bbccddeeff0011223344556677889900aa",
      "author": "payments-api",
      "changedFiles": [
        "src/Payments.Api/Payments.Api.csproj",
        "Directory.Packages.props"
      ],
      "subject": "Bump OpenTelemetry exporter version (no payment logic changes)",
      "authoredAt": "2026-09-01T11:00:00Z"
    },
    "build": {
      "sourceVersion": "aa1199bbccddeeff0011223344556677889900aa",
      "result": "failed",
      "sourceBranch": "main",
      "id": "2026.09.04.019",
      "pipeline": "payments-api-ci"
    },
    "configuration": "",
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "payments-api-ci",
      "CI": "true",
      "CLUSTER": "staging-eastus-shared",
      "MAINTENANCE_WINDOW": "2026-09-04T02:00:00Z/2026-09-04T04:00:00Z",
      "PAYMENT_URL": "http://payment-svc:8080",
      "BUILD_ID": "2026.09.04.019"
    },
    "changedFiles": [
      "src/Payments.Api/Payments.Api.csproj",
      "Directory.Packages.props"
    ],
    "dependencies": [
      {
        "endpoint": "http://payment-svc:8080",
        "name": "payment-svc",
        "status": "NotReady",
        "reason": "ImagePullBackOff during shared-cluster maintenance window"
      },
      {
        "endpoint": "http://payments-api:80",
        "name": "payments-api",
        "status": "Ready"
      }
    ]
  },
  "trust": {
    "missingEvidence": [
      "screenshot",
      "apiResponse",
      "configuration"
    ],
    "band": "high",
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "build",
      "commit",
      "dependencies",
      "history"
    ],
    "evidenceScore": 83,
    "proceedToClassification": true,
    "humanApprovalRequired": true
  },
  "history": [
    {
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "category": "product",
      "testName": "creates_order_returns_created",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z"
    },
    {
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "category": "test",
      "testName": "submits_checkout_order",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z"
    },
    {
      "summary": "Tcp connection timeout to payment-svc:8080 in the shared staging cluster during a platform maintenance window.",
      "id": "hist-2026-06-18-payment-timeout",
      "resolution": "No product change. Staging payment stub was restarted. Same commit passed on the next pipeline run.",
      "category": "environment",
      "testName": "authorizes_payment",
      "changedFiles": [],
      "date": "2026-06-18T22:41:00Z"
    }
  ],
  "collectedAt": "2026-09-06T00:57:26.1984741Z",
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "dependency",
      "path": "dependencies.json"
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
  "schemaVersion": "1.0"
}

## Your task
Produce:
1. Suggested investigation path (ordered steps an engineer can follow today).
2. Relevant logs and fields to re-check (quote them; do not invent new ones).
3. Possible root cause (one sentence) labeled as hypothesis, not fact.
4. Reproduction steps that another engineer could run.
5. Suggested owner/team, with a reason grounded in the failing layer (test repo, product service, platform, vendor).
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

## Stage 4 recommendation (approved for review)
<paste Stage 4 assistant output here>

## Evidence bundle (source of truth)
{
  "failures": [
    {
      "failure": {
        "stdout": "",
        "message": "A connection attempt failed because the connected party did not properly respond after a period of time. payment-svc:8080",
        "stderr": "curl: (28) Connection timed out after 30000 ms to payment-svc:8080\nNo HTTP status received.",
        "stackTrace": "System.Net.Http.HttpRequestException: A connection attempt failed because the connected party did not properly respond after a period of time (payment-svc:8080).\n   at System.Net.Http.HttpClient.SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)\n   at Payments.Api.Tests.AuthorizationTests.authorizes_payment() in /src/tests/Payments.Api.Tests/AuthorizationTests.cs:line 55\n---\nSystem.Net.Sockets.SocketException: Connection timed out\n   at System.Net.Sockets.Socket.Connect(EndPoint remoteEP)",
        "type": "System.Net.Http.HttpRequestException"
      },
      "evidence": {
        "screenshots": [],
        "logs": [
          {
            "excerpt": "2026-09-04T02:10:44.000Z INFO  payments-api started. ASPNETCORE_ENVIRONMENT=Staging\r\n2026-09-04T02:10:44.200Z INFO  PAYMENT_URL=http://payment-svc:8080\r\n2026-09-04T02:10:45.011Z INFO  HTTP POST /api/payments/authorize\r\n2026-09-04T02:10:45.040Z INFO  Forwarding to payment-svc:8080/authorize\r\n2026-09-04T02:11:15.040Z ERROR HttpRequestException connection timed out payment-svc:8080\r\n2026-09-04T02:11:15.050Z WARN  Cluster event: node payment-svc-2 NotReady (image pull backoff during platform window)\r\n2026-09-04T02:11:15.060Z INFO  No application exception in payments-api. Downstream TCP never established.",
            "path": "execution.log",
            "name": "execution.log"
          }
        ],
        "apiResponses": []
      },
      "id": "authorizes-payment",
      "test": {
        "framework": "junit",
        "name": "authorizes_payment",
        "status": "failed",
        "suite": "Payments.Api.Tests.AuthorizationTests",
        "durationMs": 30990,
        "classname": "Payments.Api.Tests.AuthorizationTests",
        "file": "junit.xml"
      }
    }
  ],
  "id": "environment-service-down",
  "correlation": {
    "commit": {
      "branch": "main",
      "sha": "aa1199bbccddeeff0011223344556677889900aa",
      "author": "payments-api",
      "changedFiles": [
        "src/Payments.Api/Payments.Api.csproj",
        "Directory.Packages.props"
      ],
      "subject": "Bump OpenTelemetry exporter version (no payment logic changes)",
      "authoredAt": "2026-09-01T11:00:00Z"
    },
    "build": {
      "sourceVersion": "aa1199bbccddeeff0011223344556677889900aa",
      "result": "failed",
      "sourceBranch": "main",
      "id": "2026.09.04.019",
      "pipeline": "payments-api-ci"
    },
    "configuration": "",
    "environment": {
      "ASPNETCORE_ENVIRONMENT": "Staging",
      "BUILD_DEFINITION": "payments-api-ci",
      "CI": "true",
      "CLUSTER": "staging-eastus-shared",
      "MAINTENANCE_WINDOW": "2026-09-04T02:00:00Z/2026-09-04T04:00:00Z",
      "PAYMENT_URL": "http://payment-svc:8080",
      "BUILD_ID": "2026.09.04.019"
    },
    "changedFiles": [
      "src/Payments.Api/Payments.Api.csproj",
      "Directory.Packages.props"
    ],
    "dependencies": [
      {
        "endpoint": "http://payment-svc:8080",
        "name": "payment-svc",
        "status": "NotReady",
        "reason": "ImagePullBackOff during shared-cluster maintenance window"
      },
      {
        "endpoint": "http://payments-api:80",
        "name": "payments-api",
        "status": "Ready"
      }
    ]
  },
  "trust": {
    "missingEvidence": [
      "screenshot",
      "apiResponse",
      "configuration"
    ],
    "band": "high",
    "presentEvidence": [
      "testResult",
      "stackTrace",
      "logs",
      "environment",
      "build",
      "commit",
      "dependencies",
      "history"
    ],
    "evidenceScore": 83,
    "proceedToClassification": true,
    "humanApprovalRequired": true
  },
  "history": [
    {
      "summary": "POST /api/orders returned 500. NullReferenceException in OrderService.Create after a pricing-module change.",
      "id": "hist-2026-08-12-orders-500",
      "resolution": "Fixed null guard on PricingClient response in OrderService.cs. Test passed on retry of the same build after the hotfix.",
      "category": "product",
      "testName": "creates_order_returns_created",
      "changedFiles": [
        "src/Orders/OrderService.cs"
      ],
      "date": "2026-08-12T14:22:00Z"
    },
    {
      "summary": "Playwright timeout waiting for #submit-btn after the storefront renamed the primary CTA.",
      "id": "hist-2026-07-03-checkout-locator",
      "resolution": "Updated page object selector from #submit-btn to [data-testid='place-order']. Product behavior was correct.",
      "category": "test",
      "testName": "submits_checkout_order",
      "changedFiles": [
        "e2e/pages/checkout.page.ts"
      ],
      "date": "2026-07-03T09:10:00Z"
    },
    {
      "summary": "Tcp connection timeout to payment-svc:8080 in the shared staging cluster during a platform maintenance window.",
      "id": "hist-2026-06-18-payment-timeout",
      "resolution": "No product change. Staging payment stub was restarted. Same commit passed on the next pipeline run.",
      "category": "environment",
      "testName": "authorizes_payment",
      "changedFiles": [],
      "date": "2026-06-18T22:41:00Z"
    }
  ],
  "collectedAt": "2026-09-06T00:57:26.1984741Z",
  "sources": [
    {
      "kind": "build",
      "path": "build.json"
    },
    {
      "kind": "dependency",
      "path": "dependencies.json"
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
  "schemaVersion": "1.0"
}

## Trust summary
Evidence score: 83 / 100 (high)
Proceed to classification: True
Human approval required: true
Present: testResult, stackTrace, logs, environment, build, commit, dependencies, history
Missing: screenshot, apiResponse, configuration

Bands: high >= 80, medium >= 50, low < 50.
Low-scoring bundles should collect more evidence before classification.

## Trust gates
1. Confidence — does the quality of evidence support the recommendation?
2. Explainability — can an engineer see why this recommendation was produced?
3. Evidence traceability — does every important conclusion connect to a verifiable source in the bundle?
4. Reproducibility — can another engineer recreate the reported condition?
5. Human approval — is the action still in "AI suggests → engineer reviews → engineer approves → system acts"?

## Your task
1. Pass or fail each gate, with one sentence each.
2. List any conclusion that is not traceable to the bundle (those must be dropped or marked unknown).
3. Final verdict: approve-for-engineer-review, request-more-evidence, or reject-as-unsupported.
4. One-paragraph summary an engineer can paste into a work item, including the primary category and the recommended next action.
5. Explicit reminder: do not execute the next action until an engineer approves it.

Do NOT commit changes. Do NOT open production tickets automatically. Present results for human review.
```

