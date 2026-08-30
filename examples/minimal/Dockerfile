# Build from the repository root:
#
#   docker build -f examples/minimal/Dockerfile -t minimal .
#   docker run --rm minimal
#
# The runtime stage below is what scratch_release generates into the release
# root as Dockerfile.scratch on every `mix release`.

ARG BASE_IMAGE=elixir:1.20-alpine

FROM ${BASE_IMAGE} AS builder
ENV MIX_ENV=prod
ENV SCRATCH_RELEASE_PATH=/scratch_release
RUN mix local.hex --force

WORKDIR /scratch_release
COPY mix.exs ./
COPY lib lib

WORKDIR /app
COPY examples/minimal/mix.exs ./
COPY examples/minimal/config config
COPY examples/minimal/lib lib
RUN mix release --path /release

FROM scratch
ENV BINDIR=/erts/bin RELEASE_ROOT=/ RELEASE_SYS_CONFIG=/release/sys
COPY --from=builder /release /
ENTRYPOINT ["/erts/bin/erlexec", "-noshell", "-s", "elixir", "start_cli", "-mode", "embedded", "-config", "/release/sys", "-boot", "/release/start", "-boot_var", "RELEASE_LIB", "/lib", "-args_file", "/release/vm.args", "-extra", "--no-halt"]
