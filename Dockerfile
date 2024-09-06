# Builder and runner images, see https://hub.docker.com/r/hexpm/elixir/tags and https://hub.docker.com/_/debian
ARG ELIXIR_VERSION=1.20.4
ARG OTP_VERSION=28.5.0.6
ARG DEBIAN_VERSION=bookworm-20260824-slim

ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="debian:${DEBIAN_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

ENV MIX_ENV="prod"

COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV

# Compile-time config is copied before the dependencies so a change to it recompiles them.
COPY config/config.exs config/
RUN mix deps.compile

COPY lib lib
RUN mix compile

# Changes to config/runtime.exs don't require recompiling the code.
COPY config/runtime.exs config/
RUN mix release

FROM ${RUNNER_IMAGE}

RUN apt-get update -y && \
    apt-get install -y --no-install-recommends openssl ca-certificates && \
    apt-get clean && rm -f /var/lib/apt/lists/*_*

ENV LANG=C.UTF-8
ENV MIX_ENV="prod"
# The node never talks to other nodes, so do not open the distribution port.
ENV RELEASE_DISTRIBUTION=none
# The release stays root-owned and read-only; the launcher only writes its runtime config here.
ENV RELEASE_TMP=/tmp

WORKDIR /app
COPY --from=builder /app/_build/${MIX_ENV}/rel/notification_proxy ./

USER nobody

CMD ["/app/bin/notification_proxy", "start"]
