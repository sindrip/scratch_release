defmodule Minimal.MixProject do
  use Mix.Project

  def project do
    [
      app: :minimal,
      version: "0.1.0",
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      releases: releases()
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {Minimal.Application, []}
    ]
  end

  defp deps do
    [
      {:scratch_release, path: System.get_env("SCRATCH_RELEASE_PATH", "../.."), runtime: false}
    ]
  end

  defp releases do
    mode =
      case System.get_env("SCRATCH_RELEASE_MODE", "no_shell") do
        "no_shell" -> :no_shell
        "shell" -> :shell
      end

    [
      minimal: [
        include_executables_for: [:unix],
        steps: [:assemble, &ScratchRelease.step(&1, mode: mode)]
      ]
    ]
  end
end
