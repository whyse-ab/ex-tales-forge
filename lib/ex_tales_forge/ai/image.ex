defmodule TalesForge.AI.Image do
  @moduledoc """
  Makes images from a text prompt. The public module for images of the AI area.

  The supplier code is in an adapter (decision 0088). Today the one adapter is
  `TalesForge.AI.Image.XAI`. Set another adapter with
  `config :ex_tales_forge, :image_adapter, Module` or the `:adapter` option.

  Types: `t:result/0`.
  """

  @typedoc "A made image: its bytes, its MIME type and the time the call took."
  @type result :: %{bytes: binary(), mime: String.t(), elapsed_ms: non_neg_integer()}

  @typedoc """
  Options:

    * `:references` - images (bytes or file paths) to anchor the image to.
    * `:aspect_ratio` - for example `"16:9"`.
    * `:adapter` - the supplier module.
    * Other options go to the adapter as they are.
  """
  @type opts :: keyword()

  @callback generate(String.t(), opts()) :: {:ok, result()} | {:error, term()}

  @doc "Makes one image from `prompt`."
  @spec generate(String.t(), opts()) :: {:ok, result()} | {:error, term()}
  def generate(prompt, opts \\ []) when is_binary(prompt) do
    {adapter, opts} = Keyword.pop(opts, :adapter, default_adapter())
    adapter.generate(prompt, opts)
  end

  defp default_adapter, do: Application.fetch_env!(:ex_tales_forge, :image_adapter)
end
