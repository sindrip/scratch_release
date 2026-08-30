defmodule ScratchRelease.Elf do
  @moduledoc """
  The sliver of ELF that scratch_release needs: recognising one, and the
  `PT_INTERP` program header naming the dynamic loader.
  """

  @pt_interp 3

  @doc """
  Classifies a file.

  Returns `{:elf, interp}` for a dynamically linked executable, `{:elf, nil}`
  for an ELF without an interpreter (shared objects, static executables), and
  `:other` for anything that is not an ELF. Raises on ELF flavours the rest
  of the pipeline cannot handle (32-bit, big-endian).
  """
  @spec classify(Path.t()) :: {:elf, String.t() | nil} | :other
  def classify(path) do
    {:ok, fd} = :file.open(path, [:read, :binary, :raw])

    try do
      classify(path, :file.pread(fd, 0, 64), fd)
    after
      :file.close(fd)
    end
  end

  defp classify(path, {:ok, header}, fd)
       when byte_size(header) == 64 do
    case header do
      <<0x7F, "ELF", 2, 1, _ident_rest::binary-size(10), _type::16-little, _machine::16-little,
        _version::32, _entry::64-little, phoff::64-little, _shoff::64-little, _flags::32,
        _ehsize::16-little, phentsize::16-little, phnum::16-little, _::binary>> ->
        {:elf, interp(fd, phoff, phentsize, phnum)}

      <<0x7F, "ELF", _::binary>> ->
        raise ArgumentError, "#{path}: only 64-bit little-endian ELF is supported"

      _ ->
        :other
    end
  end

  defp classify(_path, _short_or_error, _fd), do: :other

  defp interp(_fd, _phoff, _phentsize, 0), do: nil

  defp interp(fd, phoff, phentsize, phnum) do
    {:ok, headers} = :file.pread(fd, phoff, phnum * phentsize)

    headers
    |> chunks(phentsize)
    |> Enum.find_value(fn
      <<@pt_interp::32-little, _flags::32, offset::64-little, _vaddr::64, _paddr::64,
        filesz::64-little, _::binary>> ->
        {:ok, interp} = :file.pread(fd, offset, filesz)
        String.trim_trailing(interp, <<0>>)

      _ ->
        nil
    end)
  end

  defp chunks(bin, size) do
    for offset <- 0..(byte_size(bin) - size)//size, do: binary_part(bin, offset, size)
  end
end
