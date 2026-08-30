defmodule ScratchRelease.Exec do
  @moduledoc """
  Carries out a plan from `ScratchRelease.Plan`. Steps are idempotent: a
  second run overwrites what the first produced.
  """

  @doc false
  def run(steps, root) do
    Enum.each(steps, &exec(&1, root))
  end

  defp exec({:copy, source, dst}, root) do
    path = Path.join(root, dst)
    File.mkdir_p!(Path.dirname(path))
    File.cp!(source, path)
  end

  defp exec({:symlink, target, dst}, root) do
    path = Path.join(root, dst)
    File.mkdir_p!(Path.dirname(path))
    _ = File.rm(path)
    File.ln_s!(target, path)
  end

  defp exec({:mkdir, dst}, root) do
    File.mkdir_p!(Path.join(root, dst))
  end

  defp exec({:write, dst, contents}, root) do
    path = Path.join(root, dst)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, contents)
  end
end
