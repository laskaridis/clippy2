require "rails_helper"

# The parts of the OpenAPI file that endpoints share. Run `make web:openapi` after changing this file or the specs in
# spec/requests/api_docs. Values from the environment must stay out of it, or the file would differ between machines.
RSpec.configure do |config|
  # `make web:openapi:check` generates the file elsewhere to compare it with the committed one.
  config.openapi_root = ENV.fetch("OPENAPI_ROOT") { Rails.root.join("openapi").to_s }
  config.openapi_format = :yaml
  # Fail on a response field that the schema does not describe.
  config.openapi_no_additional_properties = true

  text_limit = Clipping::MAXIMUM_TEXT_LENGTH.to_fs(:delimited)
  origin = {
    name: "Origin",
    in: :header,
    schema: { type: :string, example: "chrome-extension://<EXTENSION_ID>" }
  }

  config.openapi_specs = {
    "v1/openapi.yaml" => {
      openapi: "3.0.3",
      info: {
        title: "Clippy Web API",
        version: "v1",
        description: <<~TEXT
          The API that the Clippy browser extension uses to save and list clippings.

          A request is accepted only if it passes both checks, in this order:

          1. **Origin:** the `Origin` header is `chrome-extension://<EXTENSION_ID>`, with the ID that the server is
             configured with. `GET` requests may omit the header, but not send another origin. Otherwise the answer is
             `403`.
          2. **Session:** the session cookie of a user logged in to the web app. Otherwise the answer is `401`.

          Every answer is JSON or empty, never a redirect.
        TEXT
      },
      servers: [ { url: "http://localhost:3000", description: "Local development" } ],
      security: [ { session_cookie: [] } ],
      paths: {},
      components: {
        securitySchemes: {
          session_cookie: {
            type: :apiKey,
            in: :cookie,
            name: "_web_session",
            description: "Set by logging in to the web app. The API has no login of its own."
          }
        },
        parameters: {
          required_origin: { **origin, required: true, description: "Must be the extension's origin." },
          optional_origin: {
            **origin,
            required: false,
            description: "Must be the extension's origin if sent. Chrome omits it on the extension's `GET` requests."
          }
        },
        schemas: {
          new_clipping: {
            type: :object,
            required: %w[ clipping ],
            properties: {
              clipping: {
                type: :object,
                required: %w[ text url ],
                properties: {
                  text: {
                    type: :string,
                    description: "Must have 1 to #{text_limit} characters, not counting whitespace around it.",
                    example: "Some text"
                  },
                  url: {
                    type: :string,
                    description: "The `http` or `https` URL of the page.",
                    example: "https://www.example.com/a/b"
                  },
                  title: { type: :string, nullable: true, description: "The page's title.", example: "A page" }
                }
              }
            }
          },
          clipping: {
            type: :object,
            required: %w[ id text url title host clipped_at ],
            properties: {
              id: { type: :integer, format: :int64, example: 1 },
              text: { type: :string, example: "Some text" },
              url: { type: :string, example: "https://www.example.com/a/b" },
              title: { type: :string, nullable: true, example: "A page" },
              host: { type: :string, description: "Derived from the URL.", example: "www.example.com" },
              clipped_at: { type: :string, format: "date-time", description: "When the server received the clip." }
            }
          },
          clippings_page: {
            type: :object,
            required: %w[ clippings next_cursor ],
            properties: {
              clippings: { type: :array, items: { "$ref" => "#/components/schemas/clipping" } },
              next_cursor: {
                type: :string,
                nullable: true,
                description: "Send as `cursor` to list older clippings. Null when there are none.",
                example: "1"
              }
            }
          },
          bad_request: {
            type: :object,
            required: %w[ error ],
            properties: { error: { type: :string, enum: %w[ bad_request ] } }
          },
          unauthenticated: {
            type: :object,
            required: %w[ error ],
            properties: {
              error: {
                type: :string,
                description: "A message for people. Rely on the status instead.",
                example: "You need to sign in or sign up before continuing."
              }
            }
          },
          forbidden_origin: {
            type: :object,
            required: %w[ error ],
            properties: { error: { type: :string, enum: %w[ forbidden_origin ] } }
          },
          invalid_clipping: {
            type: :object,
            required: %w[ errors ],
            properties: {
              errors: {
                type: :object,
                description: "The invalid fields, each with its errors.",
                properties: {
                  text: {
                    type: :array,
                    items: {
                      type: :object,
                      required: %w[ error ],
                      properties: {
                        error: { type: :string, enum: %w[ blank too_long ] },
                        count: { type: :integer, description: "The most characters allowed, with `too_long`." }
                      }
                    }
                  },
                  url: {
                    type: :array,
                    items: {
                      type: :object,
                      required: %w[ error ],
                      properties: { error: { type: :string, enum: %w[ blank invalid ] } }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
end
