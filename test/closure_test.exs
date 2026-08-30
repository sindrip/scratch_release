defmodule ScratchRelease.ClosureTest do
  use ExUnit.Case, async: true

  alias ScratchRelease.Closure

  test "parses musl loader listings" do
    out = """
    \t/lib/ld-musl-x86_64.so.1 (0x7f81cbc61000)
    \tlibcrypto.so.3 => /lib/libcrypto.so.3 (0x7f81cb800000)
    \tlibc.so => /lib/ld-musl-x86_64.so.1 (0x7f81cbc61000)
    """

    assert Closure.parse_listing(out, "beam.smp") == [
             "/lib/ld-musl-x86_64.so.1",
             "/lib/libcrypto.so.3",
             "/lib/ld-musl-x86_64.so.1"
           ]
  end

  test "parses glibc loader listings, skipping the vdso" do
    out = """
    \tlinux-vdso.so.1 (0x00007fff32bc4000)
    \tlibc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x00007f2a1ac00000)
    \t/lib64/ld-linux-x86-64.so.2 (0x00007f2a1b06e000)
    """

    assert Closure.parse_listing(out, "beam.smp") == [
             "/lib/x86_64-linux-gnu/libc.so.6",
             "/lib64/ld-linux-x86-64.so.2"
           ]
  end

  test "a missing library is an error, not a thinner image" do
    out = "\tlibfoo.so.1 => not found\n"

    assert_raise Mix.Error, ~r/needs libfoo\.so\.1/, fn ->
      Closure.parse_listing(out, "crypto.so")
    end
  end

  test "unrecognised loader output is an error" do
    assert_raise Mix.Error, ~r/unrecognised/, fn ->
      Closure.parse_listing("something entirely unexpected here\n", "beam.smp")
    end
  end
end
