defmodule ScratchRelease.IntegrationTest do
  use ExUnit.Case

  @moduletag :docker
  @moduletag timeout: 600_000

  @tag_name "scratch_release_minimal:test"

  test "the minimal example boots in a scratch image" do
    root = Path.expand("..", __DIR__)

    {out, status} =
      System.cmd(
        "docker",
        ["build", "-f", "examples/minimal/Dockerfile", "-t", @tag_name, "."],
        cd: root,
        stderr_to_stdout: true
      )

    assert status == 0, out

    {out, status} = System.cmd("docker", ["run", "--rm", @tag_name], stderr_to_stdout: true)

    assert status == 0, out
    assert out =~ "hello from a scratch image"
  end
end
