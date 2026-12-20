defmodule TalesForge.AI.Image.XAI do
  @moduledoc """
  The xAI image adapter of `TalesForge.AI.Image`.

  With no reference image it calls `/v1/images/generations`. With one or
  more reference images it calls `/v1/images/edits` (JSON body, each image a
  base64 data URI). The model is `XAI_IMAGE_MODEL`, default
  `grok-imagine-image`. The key is `XAI_API_KEY`.

  Test hook: `config :ex_tales_forge, :image_req_options, plug: {Req.Test, ...}`.
  """

  alias TalesForge.Ops.Config

  @doc "Makes one image. See `TalesForge.AI.Image.generate/2`."
  @spec generate(String.t(), keyword()) :: {:ok, map()} | {:error, term()}
  def generate(prompt, opts) do
    key = Keyword.get_lazy(opts, :api_key, &Config.xai_api_key/0)

    if key == "",
      do: {:error, :missing_xai_api_key},
      else: timed(fn -> request(prompt, opts, key) end)
  end

  defp timed(fun) do
    started = System.monotonic_time(:millisecond)

    with {:ok, image} <- fun.(),
         do: {:ok, Map.put(image, :elapsed_ms, System.monotonic_time(:millisecond) - started)}
  end

  defp request(prompt, opts, key) do
    refs = Keyword.get(opts, :references, [])

    with {:ok, images} <- data_uris(refs) do
      {path, body} = body(prompt, images, opts)

      (base() <> path)
      |> Req.post(
        [json: body, auth: {:bearer, key}, retry: false, receive_timeout: 180_000] ++
          req_options(opts)
      )
      |> image(opts)
    end
  end

  @doc false
  @spec body(String.t(), [String.t()], keyword()) :: {String.t(), map()}
  def body(prompt, images, opts) do
    base =
      %{
        "model" => System.get_env("XAI_IMAGE_MODEL", "grok-imagine-image"),
        "prompt" => prompt,
        "response_format" => "b64_json"
      }
      |> put_opt("aspect_ratio", opts[:aspect_ratio])

    case images do
      [] -> {"/images/generations", base}
      [one] -> {"/images/edits", Map.put(base, "image", image_url(one))}
      many -> {"/images/edits", Map.put(base, "images", Enum.map(many, &image_url/1))}
    end
  end

  defp put_opt(map, _key, nil), do: map
  defp put_opt(map, key, value), do: Map.put(map, key, value)

  defp image_url(uri), do: %{"type" => "image_url", "url" => uri}

  defp data_uris(refs) do
    Enum.reduce_while(refs, {:ok, []}, fn ref, {:ok, acc} ->
      case bytes(ref) do
        {:ok, bin} -> {:cont, {:ok, acc ++ ["data:#{mime(bin)};base64," <> Base.encode64(bin)]}}
        error -> {:halt, error}
      end
    end)
  end

  defp bytes(ref) when is_binary(ref) do
    cond do
      mime(ref) != "application/octet-stream" -> {:ok, ref}
      File.regular?(ref) -> File.read(ref)
      true -> {:error, {:reference_not_found, ref}}
    end
  end

  defp image({:ok, %{status: 200, body: %{"data" => [first | _]}}}, opts), do: decode(first, opts)

  defp image({:ok, %{status: status, body: body}}, _opts),
    do: {:error, {:api_error, status, body}}

  defp image({:error, reason}, _opts), do: {:error, reason}

  defp decode(%{"b64_json" => b64}, _opts) when is_binary(b64) do
    case Base.decode64(b64) do
      {:ok, bin} -> {:ok, %{bytes: bin, mime: mime(bin)}}
      :error -> {:error, :bad_b64_json}
    end
  end

  defp decode(%{"url" => url}, opts) when is_binary(url) do
    case Req.get(url, [retry: false, decode_body: false] ++ req_options(opts)) do
      {:ok, %{status: 200, body: bin}} -> {:ok, %{bytes: bin, mime: mime(bin)}}
      {:ok, %{status: status}} -> {:error, {:download_error, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp decode(other, _opts), do: {:error, {:no_image, other}}

  @doc false
  @spec mime(binary()) :: String.t()
  def mime(<<0x89, "PNG", _::binary>>), do: "image/png"
  def mime(<<0xFF, 0xD8, 0xFF, _::binary>>), do: "image/jpeg"
  def mime(<<"RIFF", _::binary-size(4), "WEBP", _::binary>>), do: "image/webp"
  def mime(_), do: "application/octet-stream"

  defp base, do: Application.get_env(:ex_tales_forge, :xai_api_base, "https://api.x.ai/v1")

  defp req_options(opts),
    do:
      Application.get_env(:ex_tales_forge, :image_req_options, []) ++
        Keyword.get(opts, :req_options, [])
end
