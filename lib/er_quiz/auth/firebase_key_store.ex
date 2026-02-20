defmodule ErQuiz.Auth.FirebaseKeyStore do
  @moduledoc """
  Caches Firebase public keys used to verify JWT signatures.

  Fetches X.509 certificates from Google's public key endpoint,
  extracts RSA public keys, and stores them in ETS. Keys are
  refreshed automatically based on the Cache-Control max-age header.
  """

  use GenServer

  @keys_url ~c"https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"
  @table :firebase_public_keys
  @default_refresh_ms :timer.hours(1)

  # Public API

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @spec get_key(String.t()) :: {:ok, map()} | {:error, :key_not_found}
  def get_key(kid) do
    case :ets.lookup(@table, kid) do
      [{^kid, key}] -> {:ok, key}
      [] -> {:error, :key_not_found}
    end
  end

  # GenServer callbacks

  @impl true
  def init(_opts) do
    table = :ets.new(@table, [:set, :named_table, :public, read_concurrency: true])
    send(self(), :refresh)
    {:ok, %{table: table}}
  end

  @impl true
  def handle_info(:refresh, state) do
    refresh_ms =
      case fetch_keys() do
        {:ok, keys, max_age} ->
          store_keys(keys)
          max_age

        {:error, _reason} ->
          @default_refresh_ms
      end

    Process.send_after(self(), :refresh, refresh_ms)
    {:noreply, state}
  end

  # Private

  defp fetch_keys do
    ssl_opts = [
      verify: :verify_peer,
      cacerts: :public_key.cacerts_get(),
      depth: 3,
      customize_hostname_check: [
        match_fun: :public_key.pkix_verify_hostname_match_fun(:https)
      ]
    ]

    http_opts = [ssl: ssl_opts]

    case :httpc.request(:get, {@keys_url, []}, http_opts, body_format: :binary) do
      {:ok, {{_, 200, _}, headers, body}} ->
        keys = parse_certificates(body)
        max_age = parse_max_age(headers)
        {:ok, keys, max_age}

      {:ok, {{_, status, _}, _headers, _body}} ->
        {:error, {:http_error, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp parse_certificates(body) do
    body
    |> Jason.decode!()
    |> Enum.map(fn {kid, pem} ->
      [{:Certificate, der, _}] = :public_key.pem_decode(pem)
      cert = :public_key.pkix_decode_cert(der, :otp)

      public_key =
        cert
        |> elem(1)
        |> elem(7)
        |> elem(2)

      {_module, jwk_map} = public_key |> JOSE.JWK.from_key() |> JOSE.JWK.to_map()
      {kid, jwk_map}
    end)
  end

  defp store_keys(keys) do
    :ets.delete_all_objects(@table)

    Enum.each(keys, fn {kid, jwk} ->
      :ets.insert(@table, {kid, jwk})
    end)
  end

  defp parse_max_age(headers) do
    headers
    |> Enum.find_value(fn
      {~c"cache-control", value} -> to_string(value)
      _ -> nil
    end)
    |> case do
      nil ->
        @default_refresh_ms

      cache_control ->
        case Regex.run(~r/max-age=(\d+)/, cache_control) do
          [_, seconds] -> String.to_integer(seconds) * 1000
          _ -> @default_refresh_ms
        end
    end
  end
end
