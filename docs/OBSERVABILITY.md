# Query the telemetry

Use [`gcx`](https://github.com/grafana/gcx), Grafana's CLI, to query the local metrics, logs and traces of `web/` from
the shell. People can use Grafana at http://localhost:3001 instead.

## Set up

1. [Install `gcx`](https://github.com/grafana/gcx/blob/main/docs/sources/installation.md). The examples were tested with
   version 1.12.0. You also need `jq`.
2. Start the services with `make local:env:up` and the app with `bin/dev` in `web/`. In the background use
   `bin/dev web`, because the Tailwind watcher stops when `stdin` is closed and takes the app with it.
   This does not rebuild the CSS.
3. Add a new token to the git ignored `.env` next to the `.envrc` that `direnv` loads in your checkout. A worktree can
   have its own copy of both. `direnv status` shows the path. The `.envrc` must load `.env` with `dotenv`. The output
   also turns off the usage statistics `gcx` sends to Grafana Labs.

   ```sh
   make -s local:gcx:env >> .env
   ```

4. Check the token. This prints a name that starts with `sa-`, or fails with a 401 if the token is missing or no longer
   valid.

   ```sh
   gcx api /api/user --jq .login
   ```

If your shell does not load `direnv`, put `direnv exec .` before each `gcx` command.

The token is lost when the container is recreated. Repeat steps 3 and 4 then. The last token in `.env` wins.

## What the token protects

The token has Grafana's Viewer role. It can query all data sources, but cannot change dashboards, data sources or
telemetry. It guards against mistakes, not against misuse.

- The image gives anyone on this machine without a valid token the Admin role. Queries still work with a missing or old
  token, but so do changes, so do step 4 before you rely on it.
- Grafana passes GET requests on to the stores, and one of them shuts Loki down. Use `gcx api` only for the check above.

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

Which queries did a request run, and how long did each take? This uses the `trace_id` from above.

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
- **No traces.** They are sent only when `OTEL_EXPORTER_OTLP_ENDPOINT` is set in `web/.env`.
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
