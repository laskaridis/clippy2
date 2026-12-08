# REST for all web APIs

## Status

Accepted (2026-11-06)

## Context

The Rails app exposes a JSON API to the Chrome extension (`POST /api/v1/clippings`). More endpoints and clients will follow: search, labels, other browser extensions, perhaps a mobile app. Without a shared convention, endpoints tend to drift into ad hoc RPC-style URLs, inconsistent status codes and inconsistent error shapes, which makes every new client harder to write.

## Decision

- All web APIs are RESTful JSON APIs (Richardson maturity level 2: resources plus HTTP verbs and status codes; hypermedia/HATEOAS is not required):
- API versioning scheme wil use `/api/v1` convention.

## Consequences

- Clients can rely on predictable URLs, verbs, status codes and errors. Adding endpoints for search or labels follows an established pattern.
- Without hypermedia, clients hard-code URL patterns, which is acceptable while the client set is small.
