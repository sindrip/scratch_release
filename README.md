# ScratchRelease

A `mix release` step that packages a release so it can run in a `FROM scratch`
docker image — by default with **no shell at all**: the image contains the
release, its shared libraries, and nothing else, and starts the VM directly.

How it works, in one breath: the release directory becomes the image root; the
dynamic loader is read from the ELF `PT_INTERP` header of the release's own
executables; that loader is asked (`--list`, the mechanism behind `ldd`) for
the transitive shared-library closure of every executable and NIF, which is
copied to its original absolute paths; and the exact VM invocation is captured
from the release's own launch scripts (`ELIXIR_CLI_DRY_RUN=1`), so the boot
line cannot drift from the Elixir version that assembled the release.

## Usage

Add the dependency and the release step:

```elixir
defp deps do
  [
    {:scratch_release, "~> 0.2", runtime: false}
  ]
end

defp releases do
  [
    my_app: [
      include_executables_for: [:unix],
      steps: [:assemble, &ScratchRelease.step/1]
    ]
  ]
end
```

Build the release inside your Linux build container. The step writes a
generated `Dockerfile.scratch` into the release root containing the runtime
stage — version-independent thanks to `erts -> erts-<vsn>` and
`release -> releases/<vsn>` symlinks the step creates:

```dockerfile
FROM scratch
ENV BINDIR=/erts/bin RELEASE_ROOT=/ RELEASE_SYS_CONFIG=/release/sys
COPY --from=builder /release /
ENTRYPOINT ["/erts/bin/erlexec", "-noshell", "-s", "elixir", "start_cli", \
  "-mode", "embedded", "-config", "/release/sys", "-boot", "/release/start", \
  "-boot_var", "RELEASE_LIB", "/lib", "-args_file", "/release/vm.args", \
  "-extra", "--no-halt"]
```

See `examples/minimal` for complete two-stage Dockerfiles of both modes
(`Dockerfile` for `:no_shell`, `Dockerfile.shell` for `:shell`).

## Options

Pass options by closing over them in the step:

```elixir
steps: [:assemble, &ScratchRelease.step(&1, mode: :shell, include: [:ca_certificates])]
```

* `mode: :no_shell` (default) — no shell in the image; `erlexec` is the
  entrypoint.
* `mode: :shell` — additionally copies the shell and coreutils the stock
  `bin/<name>` script needs (deduplicated: on busybox systems the binary is
  copied once and the tools become symlinks), so `start`, `remote`, `rpc`,
  `stop` and the daemon commands keep working. The entrypoint is
  `["/bin/<name>", "start"]`. Distribution and epmd work inside the
  container: the integration suite `docker exec`s `rpc` against a running
  node.
* `include: [:ca_certificates]` — copies the build image's CA bundle
  (`/etc/ssl/certs/ca-certificates.crt`). Consider the
  [`castore`](https://hex.pm/packages/castore) package instead — certificates
  as a dependency, no filesystem assumption.
* `include: [:tmp]` — creates a `tmp/` directory in the image root.
* `dry_run: true` — print the plan instead of executing it.

## What `:no_shell` gives up

* `os:cmd/1` and `:erlang.open_port({:spawn, _}, _)` exec `/bin/sh` and will
  fail. If a dependency shells out, use `mode: :shell`.
* `bin/my_app remote` / `rpc` / `stop` need the launch scripts and a shell —
  use `mode: :shell` if you rely on them. Stopping in `:no_shell` mode is
  what containers do anyway: signals (`docker stop`).
* Distribution is off. To opt in, add `-sname`/`-setcookie` and the epmd-less
  flags (`-start_epmd false -erl_epmd_port ...`) to `rel/vm.args.eex` — the
  stock template documents them.
* `reboot_system_after_config: true` is refused: its boot path rewrites
  `sys.config` at runtime. The default no-reboot config providers
  (`config/runtime.exs`) work fine, read-only.

## Runtime facts worth knowing

* **DNS on glibc**: glibc resolves hostnames through `dlopen`ed NSS modules
  the loader listing cannot see. Build on a musl base image (Alpine) — the
  example does — or expect DNS to fail on glibc-based builders.
* **TLS**: a scratch image has no CA store; use `castore` or
  `include: [:ca_certificates]`.
* **Crash dumps**: set `-env ERL_CRASH_DUMP /tmp/erl_crash.dump` in `vm.args`
  together with `include: [:tmp]` if you want them.
* **A one-line ESOCK warning at boot** about `libsctp.so.1` is harmless:
  Erlang's socket layer `dlopen`s SCTP support opportunistically, and the
  loader listing cannot see `dlopen`. Ignore it unless you use SCTP.

## Requirements

* Elixir ~> 1.15, a release with bundled ERTS, built on Linux (in your build
  container), for 64-bit little-endian targets.

The docs can be found at <https://hexdocs.pm/scratch_release>.
