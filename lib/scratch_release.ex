defmodule ScratchRelease do
  @moduledoc """
  A `mix release` step that packages a release so it can run in a
  `FROM scratch` docker image.

  The release directory becomes the image root: the dynamic loader is read
  from the ELF `PT_INTERP` header of the release's own executables, that
  loader is asked (`--list`, the mechanism behind `ldd`) for the transitive
  shared-library closure of every executable and NIF in the release, and the
  closure is copied to its original absolute paths inside the release. In the
  default `:no_shell` mode the exact VM invocation is captured from the
  release's own launch scripts, so the image starts `erlexec` directly and
  ships no shell at all.

  Add the step after `:assemble` and build the release inside your Linux
  build container:

      defp releases do
        [
          my_app: [
            include_executables_for: [:unix],
            steps: [:assemble, &ScratchRelease.step/1]
          ]
        ]
      end

  The step writes a generated `Dockerfile.scratch` into the release root
  containing the runtime stage for your Dockerfile.
  """

  alias ScratchRelease.{Boot, Closure, Exec, Plan}

  @modes [:no_shell, :shell]
  @includes [:ca_certificates, :tmp]

  @doc """
  The release step.

  Options are passed by closing over them:

      steps: [:assemble, &ScratchRelease.step(&1, mode: :shell)]

    * `:mode` - `:no_shell` (default) ships no shell; the generated
      runtime stage starts `erlexec` directly. `:shell` also copies the
      shell and coreutils the stock `bin/<name>` script needs, keeping all
      of its commands (`start`, `remote`, `rpc`, ...) working.

    * `:include` - extras: `:ca_certificates` copies the build image's CA
      bundle, `:tmp` creates a `tmp/` directory in the image root.

    * `:dry_run` - print the plan instead of executing it.

  ## What `:no_shell` gives up

  `os:cmd/1` and `:erlang.open_port({:spawn, _}, _)` need `/bin/sh` and will
  fail; `bin/<name> remote`, `rpc`, `stop` and the daemon commands need the
  scripts. Distribution is off unless configured in `vm.args` (use the
  epmd-less flags the stock template suggests). Releases that set
  `reboot_system_after_config: true` are refused - the reboot path rewrites
  `sys.config` at boot, which the read-only invocation does not support.
  """
  @spec step(Mix.Release.t(), keyword()) :: Mix.Release.t()
  def step(%Mix.Release{} = release, opts \\ []) do
    opts = validate!(release, opts)

    tools = if opts[:mode] == :shell, do: Closure.tools(), else: []
    closure = Closure.of(release, Enum.map(tools, fn {_path, real} -> real end))
    boot = if opts[:mode] == :no_shell, do: Boot.capture(release), else: nil
    plan = Plan.build(release, closure, tools, boot, opts)

    if opts[:dry_run] do
      Enum.each(plan, &Mix.shell().info(["* plan ", inspect(&1)]))
    else
      Exec.run(plan, release.path)
      announce(release, plan)
    end

    release
  end

  defp validate!(release, opts) do
    opts = Keyword.validate!(opts, mode: :no_shell, include: [], dry_run: false)

    unless :os.type() == {:unix, :linux} do
      Mix.raise(
        "scratch_release packages Linux releases and must run inside the Linux " <>
          "build container, got: #{inspect(:os.type())}"
      )
    end

    unless opts[:mode] in @modes do
      Mix.raise(
        "unknown scratch_release mode #{inspect(opts[:mode])}, expected one of #{inspect(@modes)}"
      )
    end

    case Enum.reject(opts[:include], &(&1 in @includes)) do
      [] ->
        :ok

      unknown ->
        Mix.raise(
          "unknown scratch_release includes #{inspect(unknown)}, expected a subset of #{inspect(@includes)}"
        )
    end

    unless release.erts_source do
      Mix.raise("scratch_release needs the ERTS bundled in the release, set include_erts: true")
    end

    if String.contains?(release.path, " ") do
      Mix.raise("scratch_release cannot handle a release path containing spaces: #{release.path}")
    end

    if opts[:mode] == :no_shell and release.config_providers != [] and
         Keyword.get(release.options, :reboot_system_after_config, false) do
      Mix.raise(
        "reboot_system_after_config: true rewrites sys.config at boot and is not " <>
          "supported in :no_shell mode; drop it or use mode: :shell"
      )
    end

    if :ca_certificates in opts[:include] and not File.exists?(Plan.ca_bundle()) do
      Mix.raise(
        "include: [:ca_certificates] requested but #{Plan.ca_bundle()} does not exist; " <>
          "install the ca-certificates package in the build image"
      )
    end

    opts
  end

  defp announce(release, plan) do
    copies = Enum.count(plan, &match?({:copy, _, _}, &1))

    Mix.shell().info([
      :green,
      "* scratch_release ",
      :reset,
      "copied #{copies} runtime files into the release, " <>
        "wrote #{Path.join(release.path, "Dockerfile.scratch")}"
    ])
  end
end
