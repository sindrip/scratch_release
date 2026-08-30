defmodule ScratchRelease.MixProject do
  use Mix.Project

  @source_url "https://github.com/sindrip/scratch_release"
  @version "0.2.0"

  def project do
    [
      app: :scratch_release,
      version: @version,
      elixir: "~> 1.15",
      deps: deps(),
      package: package(),
      docs: [extras: ["README.md"]],
      name: "ScratchRelease",
      description: "Package a release that can run in a scratch docker image",
      source_url: @source_url
    ]
  end

  def cli do
    [preferred_envs: [docs: :docs, "hex.build": :docs, "hex.publish": :docs]]
  end

  def application do
    []
  end

  defp deps do
    [
      {:ex_doc, "~> 0.34", only: :docs, runtime: false}
    ]
  end

  defp package do
    [
      files: ["lib", "mix.exs", "README.md", "LICENSE"],
      licenses: ["MIT"],
      links: %{"GitHub" => @source_url}
    ]
  end
end
