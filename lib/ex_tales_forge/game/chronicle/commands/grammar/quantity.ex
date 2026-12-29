defmodule TalesForge.Game.Chronicle.Commands.Grammar.Quantity do
  @moduledoc "The one quantity reader: digits, number words one to twenty, and `all` and a number."

  @number_words ~w(one two three four five six seven eight nine ten eleven twelve
                   thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty)
  @numbers @number_words |> Enum.with_index(1) |> Map.new()

  @spec in_text(String.t()) :: pos_integer() | nil
  def in_text(text) do
    text |> String.downcase() |> String.split() |> Enum.map(&clean/1) |> named()
  end

  @spec leading([String.t()]) :: {:all | pos_integer(), String.t()} | :unclear
  def leading(["all", n | rest] = words) do
    case number(clean(n)) do
      nil -> first(words)
      _q when rest == [] -> :unclear
      q -> {q, Enum.join(rest, " ")}
    end
  end

  def leading(words), do: first(words)

  defp first([n | rest] = words) do
    case number(clean(n)) do
      nil -> {:all, Enum.join(words, " ")}
      _q when rest == [] -> :unclear
      q -> {q, Enum.join(rest, " ")}
    end
  end

  @spec asked(atom(), {:ok, term()} | :missing | :unclear, {String.t(), String.t()}) ::
          term()
  def asked(_type, {:ok, {:coins, _copper} = coins}, _text), do: coins

  def asked(type, {:ok, {want, item}}, {_value, text}) do
    case in_text(text) do
      nil -> {want, item}
      n -> with_quantity(type, n, item)
    end
  end

  def asked(_type, _unclear, {value, _text}), do: {:all, value}

  defp with_quantity(type, n, item) do
    coins(type, leading([Integer.to_string(n) | String.split(String.downcase(item))]))
  end

  defp named([]), do: nil
  defp named(["all", n | rest]), do: number(n) || named([n | rest])
  defp named([word | rest]), do: number(word) || named(rest)

  @spec number(String.t()) :: pos_integer() | nil
  def number(word) do
    case Integer.parse(word) do
      {n, ""} when n > 0 -> n
      _not_digits -> Map.get(@numbers, word)
    end
  end

  defp clean(word), do: String.replace(word, ~r/^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$/u, "")

  @units %{"copper" => 1, "silver" => 10, "gold" => 500}

  @spec coins(atom(), term()) :: term()
  def coins(:item_or_coins, {n, units} = item) when is_integer(n) do
    words = String.split(units)

    if Enum.all?(words, &Map.has_key?(@units, String.trim_trailing(&1, "s"))) do
      unit = words |> hd() |> String.trim_trailing("s")
      {:coins, n * @units[unit]}
    else
      item
    end
  end

  def coins(_type, item), do: item
end
