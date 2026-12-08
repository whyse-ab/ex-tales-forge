defmodule TalesForge.Game.JevWindow do
  @moduledoc """
  The rolling window of exchanges Jev reads beside the player's line: the last
  N exchanges, oldest first, each a player line and the reply to it (the GM or
  an NPC). An opening scene is an exchange with no player line. The oldest
  exchanges drop first when the window passes its token budget
  (`TalesForge.Config.jev_window_tokens/0`). Tokens are estimated as
  characters / 4.
  """

  alias TalesForge.Config

  @player_chars 300
  @reply_chars 800

  @typedoc "One exchange: the player's line (nil for an opening scene) and the reply (nil when not kept)."
  @type exchange :: %{required(String.t()) => String.t() | nil}

  @doc """
  The last `opts[:window]` of `exchanges` (oldest first), with each player
  line cut to #{@player_chars} characters and each reply to its last
  #{@reply_chars}, then the oldest dropped until the rest fits in
  `opts[:window_tokens]` tokens. Missing options come from `TalesForge.Config`.

      iex> alias TalesForge.Game.JevWindow
      iex> ex = for i <- 1..3, do: %{"player" => "line \#{i}", "reply" => String.duplicate("r", 400)}
      iex> JevWindow.window(ex, window: 2, window_tokens: 1000) |> Enum.map(& &1["player"])
      ["line 2", "line 3"]
      iex> JevWindow.window(ex, window: 3, window_tokens: 150) |> Enum.map(& &1["player"])
      ["line 3"]
      iex> JevWindow.window(ex, window: 0, window_tokens: 1000)
      []
  """
  @spec window([exchange()] | nil, keyword()) :: [exchange()]
  def window(exchanges, opts \\ [])

  def window(exchanges, opts) when is_list(exchanges) do
    exchanges
    |> Enum.take(-(opts[:window] || Config.jev_window_exchanges()))
    |> Enum.map(&clip/1)
    |> fit(opts[:window_tokens] || Config.jev_window_tokens())
  end

  def window(nil, _opts), do: []

  @doc """
  The last `chars` characters (default `TalesForge.Config.jev_window_tail_chars/0`)
  of the reply of the last of `exchanges`, or nil when there is none to read
  (0 chars, no exchange or no reply).

      iex> alias TalesForge.Game.JevWindow
      iex> JevWindow.tail([%{"player" => "hi", "reply" => "Brenna nods slowly."}], 5)
      "owly."
      iex> JevWindow.tail([%{"player" => "hi", "reply" => "Brenna nods."}], 0)
      nil
      iex> JevWindow.tail([], 5)
      nil
  """
  @spec tail([exchange()], non_neg_integer()) :: String.t() | nil
  def tail(exchanges, chars \\ Config.jev_window_tail_chars()) do
    reply = exchanges |> List.last(%{}) |> Map.get("reply")
    if chars > 0 and reply, do: String.slice(reply, -chars, chars)
  end

  defp clip(%{} = exchange) do
    player = exchange["player"] && String.slice(exchange["player"], 0, @player_chars)
    reply = exchange["reply"] && String.slice(exchange["reply"], -@reply_chars, @reply_chars)
    for {k, v} <- [{"player", player}, {"reply", reply}], v, into: %{}, do: {k, v}
  end

  defp fit(exchanges, budget) do
    if tokens(exchanges) > budget and exchanges != [],
      do: fit(tl(exchanges), budget),
      else: exchanges
  end

  defp tokens(exchanges) do
    chars =
      for e <- exchanges, text <- Map.values(e), reduce: 0, do: (n -> n + String.length(text))

    div(chars + 3, 4)
  end
end
