defmodule MingleCipher do
  import Bitwise

  def pack_pair(hi, lo), do: mingle(hi, lo)

  def unpack_hi(packed), do: select(packed, u32(2_863_311_530))
  def unpack_lo(packed), do: select(packed, u32(1_431_655_765))

  def u32(n), do: band(n, 0xFFFF_FFFF)

  def mingle(a, b) do
    Enum.reduce(0..15, 0, fn i, acc ->
      b_a = bsl(band(bsr(a, i), 1), i * 2 + 1)
      b_b = bsl(band(bsr(b, i), 1), i * 2)
      bor(acc, bor(b_a, b_b))
    end)
  end

  def select(val, mask) do
    {res, _} =
      Enum.reduce(0..31, {0, 0}, fn i, {acc, pos} ->
        if band(bsr(mask, i), 1) == 1,
           do: {bor(acc, bsl(band(bsr(val, i), 1), pos)), pos + 1},
           else: {acc, pos}
      end)

    res
  end

  def run do
    secret_a = 1337
    secret_b = 4242
    key = u32(987_654_321)

    packed = pack_pair(secret_a, secret_b)
    cipher = bxor(packed, key)
    recovered = bxor(cipher, key)

    IO.puts("Ciphertext:")
    IO.inspect(cipher)
    IO.puts("Recovered:")
    IO.inspect(unpack_hi(recovered))
    IO.inspect(unpack_lo(recovered))
  end
end

MingleCipher.run()
