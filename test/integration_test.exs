defmodule ScratchRelease.IntegrationTest do
  use ExUnit.Case

  @moduletag :docker
  @moduletag timeout: 600_000

  @no_shell_tag "scratch_release_minimal:test"
  @shell_tag "scratch_release_minimal:shell-test"

  defp docker!(args, opts \\ []) do
    {out, status} = System.cmd("docker", args, [stderr_to_stdout: true] ++ opts)
    assert status == 0, "docker #{Enum.join(args, " ")} failed:\n#{out}"
    out
  end

  defp build!(dockerfile, tag) do
    root = Path.expand("..", __DIR__)
    docker!(["build", "-f", dockerfile, "-t", tag, "."], cd: root)
  end

  test "no_shell: the minimal example boots in a scratch image" do
    build!("examples/minimal/Dockerfile", @no_shell_tag)

    out = docker!(["run", "--rm", @no_shell_tag])
    assert out =~ "hello from a scratch image"
  end

  test "shell: the stock launch script works in a scratch image" do
    build!("examples/minimal/Dockerfile.shell", @shell_tag)

    out = docker!(["run", "--rm", @shell_tag])
    assert out =~ "hello from a scratch image"

    out = docker!(["run", "--rm", "--entrypoint", "/bin/minimal", @shell_tag, "version"])
    assert out =~ "minimal 0.1.0"

    out =
      docker!([
        "run",
        "--rm",
        "--entrypoint",
        "/bin/minimal",
        @shell_tag,
        "eval",
        "IO.puts(:eval_works)"
      ])

    assert out =~ "eval_works"
  end

  test "shell: rpc reaches a running node over distribution" do
    build!("examples/minimal/Dockerfile.shell", @shell_tag)

    name = "scratch_release_it_#{System.unique_integer([:positive])}"
    on_exit(fn -> System.cmd("docker", ["rm", "-f", name], stderr_to_stdout: true) end)

    docker!(["run", "-d", "-e", "STAY_RUNNING=1", "--name", name, @shell_tag])
    Process.sleep(3_000)

    out = docker!(["exec", name, "/bin/minimal", "rpc", "IO.puts(:rpc_works)"])
    assert out =~ "rpc_works"

    out = docker!(["exec", name, "/bin/minimal", "pid"])
    assert out =~ ~r/^1$/m
  end
end
