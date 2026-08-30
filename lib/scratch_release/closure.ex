defmodule ScratchRelease.Closure do
  @moduledoc """
  Discovers every file outside the release that the release needs at run
  time: the dynamic loader named by `PT_INTERP` and the transitive
  shared-library closure.

  Resolution is delegated to the loader itself (`<interp> --list`, the
  mechanism behind `ldd`) - reimplementing its search-path logic (RUNPATH,
  ld.so.conf) would only create disagreement with it. A library the loader
  cannot find is an error, never a silently thinner image.
  """

  alias ScratchRelease.Elf

  @core_tools ~w(sh dd readlink dirname basename cut sed cat grep od awk date mkdir)

  @doc """
  The runtime closure of the release plus `extras` (absolute paths of
  binaries outside the release, e.g. shell tools).

  Returns `%{interp: loader, files: paths}` where `files` includes the
  loader and every shared library, all as absolute paths.
  """
  @spec of(Mix.Release.t(), [String.t()]) :: %{interp: String.t(), files: [String.t()]}
  def of(release, extras \\ []) do
    {interps, elfs} =
      Enum.reduce(regular_files(release.path) ++ extras, {[], []}, fn path, {interps, elfs} ->
        case Elf.classify(path) do
          {:elf, nil} -> {interps, [path | elfs]}
          {:elf, interp} -> {[interp | interps], [path | elfs]}
          :other -> {interps, elfs}
        end
      end)

    interp =
      case Enum.uniq(interps) do
        [interp] ->
          interp

        [] ->
          Mix.raise("no dynamically linked executable found in #{release.path}")

        many ->
          Mix.raise("release mixes dynamic loaders: #{Enum.join(many, ", ")}")
      end

    files =
      elfs
      |> Enum.flat_map(&list(interp, &1))
      |> then(&[interp | &1])
      |> Enum.uniq()

    %{interp: interp, files: files}
  end

  @doc """
  The shell and coreutils the stock `bin/<name>` script needs, resolved
  through their symlink chains: `[{path, realpath}]`. On busybox systems
  every tool resolves to the one busybox binary.
  """
  @spec tools() :: [{String.t(), String.t()}]
  def tools do
    for name <- @core_tools do
      path = System.find_executable(name) || Mix.raise("required tool #{name} not found in PATH")
      {path, realpath(path)}
    end
  end

  defp regular_files(dir) do
    Enum.flat_map(File.ls!(dir), fn name ->
      path = Path.join(dir, name)

      case File.lstat!(path).type do
        :directory -> regular_files(path)
        :regular -> [path]
        _ -> []
      end
    end)
  end

  defp list(interp, path) do
    case System.cmd(interp, ["--list", path], stderr_to_stdout: true) do
      {out, 0} ->
        parse_listing(out, path)

      {out, status} ->
        if out =~ ~r/statically linked|not a valid dynamic program/i do
          []
        else
          Mix.raise("#{interp} --list #{path} exited with #{status}:\n#{out}")
        end
    end
  end

  @doc false
  def parse_listing(out, path) do
    out
    |> String.split("\n", trim: true)
    |> Enum.flat_map(&parse_line(&1, path))
  end

  defp parse_line(line, path) do
    case String.split(line) do
      [soname, "=>", "not" | _] ->
        Mix.raise("#{path} needs #{soname}, which the loader cannot find")

      [_soname, "=>", "/" <> _ = lib, _addr] ->
        [lib]

      ["/" <> _ = lib, _addr] ->
        [lib]

      [_vdso, _addr] ->
        []

      _ ->
        Mix.raise("unrecognised loader output for #{path}:\n#{line}")
    end
  end

  defp realpath(path, depth \\ 0) do
    if depth > 40 do
      Mix.raise("symlink loop resolving #{path}")
    end

    case File.read_link(path) do
      {:ok, target} -> realpath(Path.expand(target, Path.dirname(path)), depth + 1)
      {:error, _} -> path
    end
  end
end
