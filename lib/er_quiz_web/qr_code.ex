defmodule ErQuizWeb.QRCode do
  @moduledoc "Generates QR code SVGs for room join URLs."

  @spec generate_svg(String.t()) :: String.t()
  def generate_svg(url) do
    url
    |> EQRCode.encode()
    |> EQRCode.svg(width: 250)
  end
end
