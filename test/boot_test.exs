defmodule ScratchRelease.BootTest do
  use ExUnit.Case, async: true

  alias ScratchRelease.Boot

  @release struct(Mix.Release,
             name: :demo,
             version: "0.1.0",
             path: "/build/_build/prod/rel/demo",
             erts_version: ~c"15.2.7"
           )

  test "rewrites the captured argv to image paths" do
    argv = [
      "/build/_build/prod/rel/demo/erts-15.2.7/bin/erl",
      "-noshell",
      "-s",
      "elixir",
      "start_cli",
      "-mode",
      "embedded",
      "-setcookie",
      "secret",
      "-config",
      "/tmp/scratch_release_dry_run/demo-0.1.0-20260830-abcd.runtime",
      "-boot",
      "/build/_build/prod/rel/demo/releases/0.1.0/start",
      "-boot_var",
      "RELEASE_LIB",
      "/build/_build/prod/rel/demo/lib",
      "-args_file",
      "/build/_build/prod/rel/demo/releases/0.1.0/vm.args",
      "-extra",
      "--no-halt"
    ]

    assert Boot.rewrite(argv, @release) == [
             "/erts/bin/erlexec",
             "-noshell",
             "-s",
             "elixir",
             "start_cli",
             "-mode",
             "embedded",
             "-config",
             "/release/sys",
             "-boot",
             "/release/start",
             "-boot_var",
             "RELEASE_LIB",
             "/lib",
             "-args_file",
             "/release/vm.args",
             "-extra",
             "--no-halt"
           ]
  end

  test "refuses an argv that does not start with erl" do
    assert_raise Mix.Error, ~r/unexpected dry-run argv head/, fn ->
      Boot.rewrite(["/usr/bin/env", "erl"], @release)
    end
  end
end
