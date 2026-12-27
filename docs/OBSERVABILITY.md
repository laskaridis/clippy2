# Query the telemetry

Use [`gcx`](https://github.com/grafana/gcx), Grafana's CLI, to query the local metrics, logs and traces of `web/` from
the shell. People can use Grafana at http://localhost:3001 instead.

## Set up

1. [Install `gcx`](https://github.com/grafana/gcx/blob/main/docs/sources/installation.md). The examples were tested with
   the version in `.tool-versions`. `asdf` has no plugin for it, so it does not install it.
2. Start the services with `make local:env:up` and the app with `bin/dev` in `web/`. In the background use
   `bin/dev web`, because the Tailwind watcher stops when `stdin` is closed and takes the app with it.
   This does not rebuild the CSS.
3. Point `gcx` at the local Grafana. The last variable turns off the usage statistics it sends to Grafana Labs.

   ```sh
   export GRAFANA_SERVER=http://localhost:3001 GRAFANA_ORG_ID=1 GCX_TELEMETRY=disabled
   ```

Each new shell needs step 3 again. If you are an agent whose commands each run in a new shell, start every command that
uses `gcx` with that line.

`gcx` needs no login and has full access to the local Grafana. Agents must only query and never change or delete
anything. Do not use `gcx api`, because Grafana passes requests on to the stores and one of them shuts Loki down.

## Example queries

Always pass `--since` when you search logs or traces. Log lines are short with `-o raw`, and traces with `-o table`.

### Logs

Which requests failed recently?

```sh
gcx logs query -d loki '{service_name="clippy-web"} | json | status >= 500' --since 1h -o raw
```

Which requests spent more than 200 ms in their controller?

```sh
gcx logs query -d loki '{service_name="clippy-web"} | json | duration > 200' --since 1h -o raw
```

Which password logins were refused, for example because of a wrong password? `clippy_logins_total` below also counts the
other outcomes, such as unconfirmed accounts, rate limits and Google logins.

```sh
gcx logs query -d loki '{service_name="clippy-web"} | json | path="/users/sign_in" | status=422 | error=""' \
  --since 1h -o raw
```

### From a log line to its trace

Each line has a `trace_id`. This opens the trace of the last slow request. Change the filter to open another one.

```sh
trace_id=$(gcx logs query -d loki '{service_name="clippy-web"} | json | duration > 200' --since 1h --limit 1 \
  --jq '.data.result[0].values[0].structuredMetadata.trace_id' | tr -d '"')
gcx traces get -d tempo "$trace_id" -o table
```

### Traces

Which requests took more than 200 ms in total?

```sh
gcx traces query -d tempo '{ resource.service.name = "clippy-web" && kind = server && duration > 200ms }
  with (most_recent=true)' --since 1h -o table
```

Which queries did a request run, and how long did each take? In a new shell, set `trace_id` first, as above.

```sh
gcx traces get -d tempo "$trace_id" --llm --jq '[.trace.services[].scopes[].spans[]
  | select(.attributes["db.statement"]) | {ms: .durationMs, sql: .attributes["db.statement"]}]'
```

### Metrics

How did logins end since the app started?

```sh
gcx metrics query -d prometheus 'sum by (method, result) (clippy_logins_total)'
```

Which actions are slowest on average, in seconds?

```sh
gcx metrics query -d prometheus 'sort_desc(sum by (controller, action) (rails_request_duration_seconds_sum)
  / sum by (controller, action) (rails_request_duration_seconds_count))'
```

Which metrics exist?

```sh
gcx metrics labels -d prometheus --label __name__ --jq '[.data[] | select(test("^(rails|puma|clippy)_"))]'
```

## Which logs do not reach Loki

Loki has only one line for each request that reaches a controller. Job logs, SQL, email bodies, exception messages,
stack traces and all other `Rails.logger` messages stay in the terminal and, with `bin/dev`, in
`web/log/development.log`. That file can hold emails and tokens, so do not copy its lines into commits, issues or pull
requests.

Requests that end before a controller, such as unknown paths or an invalid query string, have a trace but no log line.

## What can mislead you

- **No logs.** They reach Loki only when the app is started with `bin/dev` and only while the container runs.
- **No traces.** They are sent only when `OTEL_EXPORTER_OTLP_ENDPOINT` or
  `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT` is set in `web/.env`.
- **Nothing from before.** Logs, traces and metrics are lost when the container is recreated, as `make local:env:down`
  does.
- **Several checkouts.** Logs come only from the checkout that started the container, and metrics only from the app that
  took port 9394 first. Traces come from all.
- **Redacted values.** Exceptions show only their type, SQL shows `?` for values and sensitive URL parameters are
  filtered. Look for the exception message in `web/log/development.log`.
- **Two durations.** `duration` in a log line covers only the controller. The trace covers the whole request, so it can
  be much longer.
- **Missing traces.** A trace search returns at most 20 traces, and not the newest ones without `most_recent=true`. Use
  `--limit` to get more.
- **Short trace ids.** Trace searches drop leading zeros. Pad the id to 32 characters before you search the logs for it.
- **Counters restart.** They start again with the app, and some appear only after their first event. Once the app stops,
  a query needs `--since` to find them.
