defmodule ScratchRelease.PlanTest do
  use ExUnit.Case, async: true

  alias ScratchRelease.Plan

  @release struct(Mix.Release,
             name: :demo,
             version: "0.1.0",
             path: "/build/_build/prod/rel/demo",
             erts_version: ~c"15.2.7"
           )

  @closure %{
    interp: "/lib/ld-musl-x86_64.so.1",
    files: ["/lib/ld-musl-x86_64.so.1", "/lib/libcrypto.so.3"]
  }

  @boot %{
    env: [{"BINDIR", "/erts/bin"}, {"RELEASE_ROOT", "/"}],
    argv: ["/erts/bin/erlexec", "-boot", "/release/start"]
  }

  defp opts(overrides \\ []) do
    Keyword.merge([mode: :no_shell, include: [], dry_run: false], overrides)
  end

  test "no_shell plan: closure copies, symlinks, generated Dockerfile" do
    plan = Plan.build(@release, @closure, [], @boot, opts())

    assert {:copy, "/lib/ld-musl-x86_64.so.1", "lib/ld-musl-x86_64.so.1"} in plan
    assert {:copy, "/lib/libcrypto.so.3", "lib/libcrypto.so.3"} in plan
    assert {:symlink, "erts-15.2.7", "erts"} in plan
    assert {:symlink, "releases/0.1.0", "release"} in plan

    assert [dockerfile] = for({:write, "Dockerfile.scratch", c} <- plan, do: c)
    assert dockerfile =~ ~s(ENV BINDIR=/erts/bin RELEASE_ROOT=/)
    assert dockerfile =~ ~s(ENTRYPOINT ["/erts/bin/erlexec", "-boot", "/release/start"])
  end

  test "shell plan: deduplicated tools, symlinks back to the real binary" do
    tools = [
      {"/bin/sh", "/bin/busybox"},
      {"/bin/sed", "/bin/busybox"},
      {"/usr/bin/dirname", "/usr/bin/dirname"}
    ]

    plan = Plan.build(@release, @closure, tools, nil, opts(mode: :shell))

    assert Enum.count(plan, &match?({:copy, "/bin/busybox", _}, &1)) == 1
    assert {:symlink, "/bin/busybox", "bin/sh"} in plan
    assert {:symlink, "/bin/busybox", "bin/sed"} in plan
    assert {:copy, "/usr/bin/dirname", "usr/bin/dirname"} in plan

    assert [dockerfile] = for({:write, "Dockerfile.scratch", c} <- plan, do: c)
    assert dockerfile =~ ~s(ENTRYPOINT ["/bin/demo", "start"])
    refute dockerfile =~ "ENV "
  end

  test "includes map to their steps" do
    plan = Plan.build(@release, @closure, [], @boot, opts(include: [:ca_certificates, :tmp]))

    assert {:copy, Plan.ca_bundle(), "etc/ssl/certs/ca-certificates.crt"} in plan
    assert {:mkdir, "tmp"} in plan
  end

  test "two steps claiming one destination differently is an error" do
    tools = [{"/bin/sh", "/lib/libcrypto.so.3"}, {"/bin/sh", "/bin/busybox"}]

    assert_raise Mix.Error, ~r/conflicting plan steps for bin\/sh/, fn ->
      Plan.build(@release, @closure, tools, nil, opts(mode: :shell))
    end
  end
end
