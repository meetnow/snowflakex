# Created by Patrick Schneider on 05.12.2016.
# Copyright (c) 2016,2020,2026 MeetNow! GmbH

defmodule Snowflakex.MixProject do
  use Mix.Project

  @version "1.3.0"
  @source_url "https://github.com/meetnow/snowflakex"

  def project do
    [
      app: :snowflakex,
      version: @version,
      elixir: "~> 1.15",
      start_permanent: Mix.env() == :prod,
      deps: deps(),

      # Hex
      description:
        "A service for generating unique ID numbers at high scale with some simple guarantees",
      package: package(),

      # Docs
      name: "Snowflakex",
      source_url: @source_url,
      homepage_url: @source_url,
      docs: docs()
    ]
  end

  def application do
    [
      mod: {Snowflakex.Application, []},
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["Apache-2.0"],
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "https://hexdocs.pm/snowflakex/changelog.html"
      },
      files: ~w(lib .formatter.exs mix.exs README.md CHANGELOG.md LICENSE)
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      extras: ["README.md", "CHANGELOG.md", "LICENSE"],
      skip_undefined_reference_warnings_on: ["CHANGELOG.md"]
    ]
  end
end
