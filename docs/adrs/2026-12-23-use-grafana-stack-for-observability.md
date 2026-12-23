# Use the Grafana stack for observability

## Status

**Status:** Accepted

## Context

The Rails app has no observability beyond the `/up` health check. We want its metrics, logs and traces in one place,
with log lines linked to their traces. The scope is local development only. There is no production deployment yet, and
the app must keep running when the observability services are down. AI agents work on this project, so they must be able
to query the telemetry without a browser. See [issue 43](https://github.com/laskaridis/clippy2/issues/43).

## Decision

Use Prometheus for metrics, Loki for logs, Tempo for traces and Grafana to view them, run locally as the single
`grafana/otel-lgtm` container with an OpenTelemetry collector in front.

## Trade-off

We give up an environment that could be promoted to production, because the image is intended for development, demo and
testing only, which is acceptable while production is out of scope.

## Reasoning

One container covers all three signals and lets Grafana link them, so local development gains one service instead of
five, and agents can query all of them from the shell with Grafana's CLI, [gcx](https://github.com/grafana/gcx).

## Consequences

- Developers see metrics, logs and traces in one UI and can move from a log line to its trace.
- Dashboards and queries are written for Grafana, PromQL, LogQL and TraceQL. Moving to another backend means rewriting
  them.
- We maintain a copy of the image's collector configuration, which must be compared with the default on every image
  upgrade.
- Agents and developers must know three query languages, so we maintain [example queries](../OBSERVABILITY.md).
- Production will need its own decision on how to host these services. The app's instrumentation and most dashboards and
  queries can be reused there, but the container cannot.

## Alternative Options

- Run Grafana, Prometheus, Loki, Tempo and the collector as separate containers.
  **Pros:** Closer to a production setup, and each service can be upgraded on its own.
  **Cons:** Five services to configure, connect and upgrade instead of one.
  **Rejected:** The extra work only pays off in production, which is out of scope.

- [OpenObserve](https://github.com/openobserve/openobserve), a single binary for all three signals.
  **Pros:** One small service that can also run in production.
  **Cons:** It receives telemetry but does not scrape metrics or read log files, so it needs a separate collector.
  **Rejected:** It takes two services to do what one does here, and its production strengths are not needed yet.

- [SigNoz](https://signoz.io/docs/install/docker/), an observability platform built on OpenTelemetry.
  **Pros:** One product with linked metrics, logs and traces, which can also run in production.
  **Cons:** It runs several containers, including ClickHouse, and needs at least 4 GB of memory for Docker.
  **Rejected:** It is too heavy for one Rails app on a developer machine.

- [Aspire dashboard](https://aspire.dev/dashboard/standalone/), a development dashboard for OpenTelemetry data.
  **Pros:** The lightest option, with one container and no storage to manage.
  **Cons:** It is made for short-term diagnostics and accepts only OpenTelemetry data.
  **Rejected:** It cannot scrape metrics or read log files, and it has no custom dashboards.

- A hosted service such as Grafana Cloud, Datadog or Honeycomb.
  **Pros:** Nothing to run locally, and ready for production.
  **Cons:** Every developer needs an account and a network connection, and telemetry leaves the machine.
  **Rejected:** Local development should not depend on an external service.
