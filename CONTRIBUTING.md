# Contributing to Frank Investigator

Thank you for your interest in Frank Investigator. Before opening a pull request or issue, please review the scope policy below.

## No Third-Party Integrations

**We are not accepting any third-party integrations, external service providers, or new third-party dependencies.**

This includes, without limitation:

- Additional LLM routers, gateways, proxies, or model-hosting providers (only the built-in `openrouter` and `openai` providers are supported)
- Additional embeddings providers or vector database backends
- Commercial SaaS connectors, telemetry/analytics services, or vendor-specific SDKs
- Promotional pull requests, referral/UTM links, or attribution headers for external products

Pull requests or issues proposing third-party integrations will be closed without merge. If you need a custom gateway or vendor integration for your own deployment, please maintain it in a fork.

## What Is Welcome

- Bug fixes with regression tests
- Improvements to content extraction, claim analysis, source classification, and fact-checking accuracy
- Security fixes and maintenance updates for existing dependencies
- Documentation and localization (`en`, `pt-BR`) improvements

## Pull Request Expectations

- Run the full local test suite (`bundle exec rails test`), RuboCop (`bin/rubocop`), Brakeman (`bin/brakeman`), and `bin/bundler-audit` before submitting.
- Keep changes focused and minimal; avoid drive-by refactors or unrelated dependencies.
- Update relevant documentation (`README.md`, `app/views/pages/methodology.html.erb`, locale files) when user-facing behavior changes.
