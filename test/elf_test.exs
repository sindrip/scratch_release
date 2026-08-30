defmodule ScratchRelease.ElfTest do
  use ExUnit.Case, async: true

  alias ScratchRelease.Elf

  @interp "/lib/ld-musl-aarch64.so.1"

  @moduletag :tmp_dir

  defp elf(interp, class \\ 2) do
    phnum = if interp, do: 1, else: 0
    interp_z = if interp, do: interp <> <<0>>, else: ""
    phoff = 64
    interp_off = phoff + 56 * phnum

    header =
      <<0x7F, "ELF", class, 1, 1, 0, 0::64, 2::16-little, 0xB7::16-little, 1::32-little, 0::64,
        phoff::64-little, 0::64, 0::32, 64::16-little, 56::16-little, phnum::16-little, 0::16,
        0::16, 0::16>>

    phdrs =
      if interp do
        <<3::32-little, 4::32-little, interp_off::64-little, 0::64, 0::64,
          byte_size(interp_z)::64-little, byte_size(interp_z)::64-little, 1::64-little>>
      else
        ""
      end

    header <> phdrs <> interp_z
  end

  defp write!(dir, name, contents) do
    path = Path.join(dir, name)
    File.write!(path, contents)
    path
  end

  test "reads PT_INTERP from a dynamically linked executable", %{tmp_dir: dir} do
    path = write!(dir, "exe", elf(@interp))
    assert Elf.classify(path) == {:elf, @interp}
  end

  test "an ELF without an interpreter classifies as {:elf, nil}", %{tmp_dir: dir} do
    path = write!(dir, "lib.so", elf(nil))
    assert Elf.classify(path) == {:elf, nil}
  end

  test "non-ELF files classify as :other", %{tmp_dir: dir} do
    script = write!(dir, "script", "#!/bin/sh\necho hello\n")
    short = write!(dir, "short", <<0x7F, "EL">>)
    empty = write!(dir, "empty", "")

    assert Elf.classify(script) == :other
    assert Elf.classify(short) == :other
    assert Elf.classify(empty) == :other
  end

  test "32-bit ELF is rejected loudly", %{tmp_dir: dir} do
    path = write!(dir, "exe32", elf(@interp, 1))

    assert_raise ArgumentError, ~r/64-bit little-endian/, fn ->
      Elf.classify(path)
    end
  end
end
