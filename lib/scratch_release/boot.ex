defmodule ScratchRelease.Boot do
  @moduledoc """
  Captures the exact VM invocation `bin/<name> start` would exec, using the
  `ELIXIR_CLI_DRY_RUN=1` escape hatch built into the release's own scripts,
  and rewrites it to image paths.

  Because the argv comes from the scripts that shipped with the release, it
  cannot drift from the Elixir version that assembled it. The rewrite strips
  the cookie (distribution is off), pins `-config` back to the pristine
  `sys.config` (the dry run may point it at a `RELEASE_TMP` copy), and maps
  the version directory onto the version-independent `release ->
  releases/<vsn>` symlink.
  """

  @doc false
  @spec capture(Mix.Release.t()) :: %{env: [{String.t(), String.t()}], argv: [String.t()]}
  def capture(release) do
    bin = Path.join([release.path, "bin", Atom.to_string(release.name)])

    unless File.exists?(bin) do
      Mix.raise("#{bin} not found; scratch_release needs include_executables_for: [:unix]")
    end

    tmp = Path.join(System.tmp_dir!(), "scratch_release_dry_run")

    env = [
      {"ELIXIR_CLI_DRY_RUN", "1"},
      {"RELEASE_DISTRIBUTION", "none"},
      {"RELEASE_COOKIE", "scratch-release-dry-run"},
      {"RELEASE_TMP", tmp}
    ]

    argv =
      case System.cmd(bin, ["start"], env: env, stderr_to_stdout: true) do
        {out, 0} ->
          out
          |> String.split("\n", trim: true)
          |> List.last()
          |> String.split(" ", trim: true)

        {out, status} ->
          Mix.raise("#{bin} start (dry run) exited with #{status}:\n#{out}")
      end

    File.rm_rf!(tmp)

    %{
      env: [
        {"BINDIR", "/erts/bin"},
        {"RELEASE_ROOT", "/"},
        {"RELEASE_SYS_CONFIG", "/release/sys"}
      ],
      argv: rewrite(argv, release)
    }
  end

  @doc false
  def rewrite([erl | args], release) do
    unless String.ends_with?(erl, "/bin/erl") do
      Mix.raise("unexpected dry-run argv head: #{erl}")
    end

    ["/erts/bin/erlexec" | rewrite_args(args, release)]
  end

  defp rewrite_args(["-setcookie", _cookie | rest], release), do: rewrite_args(rest, release)

  defp rewrite_args(["-config", _path | rest], release),
    do: ["-config", "/release/sys" | rewrite_args(rest, release)]

  defp rewrite_args([arg | rest], release),
    do: [reroot(arg, release) | rewrite_args(rest, release)]

  defp rewrite_args([], _release), do: []

  defp reroot(arg, release) do
    arg
    |> String.replace_prefix(Path.join(release.path, "releases/#{release.version}"), "/release")
    |> String.replace_prefix(release.path, "")
    |> case do
      "" -> "/"
      other -> other
    end
  end
end
