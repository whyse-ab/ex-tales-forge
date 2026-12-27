defmodule TalesForge.Accounts.ReviewerCodes do
  @moduledoc false

  require Logger

  @min_code_length 20
  @label_prefix "reviewer:label:"
  @label_pattern ~r/\A[a-z0-9_-]+\z/

  @spec named_codes(term()) :: [{String.t(), String.t()}]
  def named_codes(raw) when is_binary(raw) do
    raw
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.flat_map(&parse_entry/1)
    |> Enum.reduce([], &keep_first/2)
    |> Enum.reverse()
  end

  def named_codes(_raw), do: []

  defp parse_entry(entry) do
    case String.split(entry, ":", parts: 2) do
      [label, code] -> check_entry(String.trim(label), String.trim(code))
      [_no_colon] -> drop("an entry has no label")
    end
  end

  defp check_entry("", _code), do: drop("an entry has an empty label")

  defp check_entry(label, code) do
    cond do
      not valid_label?(label) ->
        drop("the label " <> label <> " uses characters outside a-z, 0-9, - and _")

      String.length(code) < @min_code_length ->
        drop("the code of reviewer " <> label <> " is shorter than 20 characters")

      true ->
        [{label, code}]
    end
  end

  defp drop(reason) do
    Logger.warning("REVIEWER_ACCESS_CODES: " <> reason <> "; this entry is dropped.")
    []
  end

  defp keep_first({label, code} = entry, kept) do
    if Enum.any?(kept, fn {_kept_label, kept_code} -> kept_code == code end) do
      drop("the code of reviewer " <> label <> " is used before")
      kept
    else
      [entry | kept]
    end
  end

  @spec valid_label?(term()) :: boolean()
  def valid_label?(label) when is_binary(label), do: Regex.match?(@label_pattern, label)
  def valid_label?(_label), do: false

  defp configured(config) do
    config
    |> Keyword.get(:codes, [])
    |> List.wrap()
    |> Enum.filter(fn
      {label, code} -> valid_label?(label) and long_enough?(code)
      _other -> false
    end)
  end

  @spec any_code?(keyword()) :: boolean()
  def any_code?(config), do: long_enough?(config[:code]) or configured(config) != []

  @spec check(term(), boolean()) :: {:ok, String.t()} | :error
  def check(code, enabled?) do
    config = Application.get_env(:ex_tales_forge, :reviewer_access, [])

    case {is_binary(code) and enabled?, match(code, config[:code], configured(config))} do
      {true, {:ok, owner}} -> {:ok, owner}
      {true, :shared} -> {:ok, new_owner()}
      _refused -> refuse()
    end
  end

  defp new_owner,
    do: "reviewer:" <> Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

  defp refuse do
    Process.sleep(Application.get_env(:ex_tales_forge, :reviewer_failure_delay_ms, 1_000))
    :error
  end

  defp long_enough?(value),
    do: is_binary(value) and String.length(String.trim(value)) >= @min_code_length

  defp match(code, shared, named) do
    typed = if is_binary(code), do: code, else: ""

    label =
      Enum.reduce(named, nil, fn {label, expected}, found ->
        if Plug.Crypto.secure_compare(typed, expected) and is_nil(found), do: label, else: found
      end)

    shared_match = long_enough?(shared) and Plug.Crypto.secure_compare(typed, String.trim(shared))

    cond do
      is_binary(label) -> {:ok, @label_prefix <> label}
      shared_match -> :shared
      true -> :error
    end
  end

  defp label(@label_prefix <> label) do
    if valid_label?(label), do: label
  end

  defp label(_owner), do: nil

  @spec viewer_label(term()) :: String.t()
  def viewer_label(owner), do: label(owner) || "Reviewer"

  @spec player_name(term()) :: String.t()
  def player_name(owner) when is_binary(owner) do
    cond do
      label = label(owner) -> label
      reviewer?(owner) -> "Reviewer"
      player = TalesForge.Accounts.Players.get(owner) -> x_name(player)
      true -> owner
    end
  end

  def player_name(_owner), do: "Team"

  defp reviewer?("reviewer:" <> rest), do: rest != ""
  defp reviewer?(_owner), do: false

  defp x_name(%{x_username: username}) when is_binary(username) and username != "", do: username
  defp x_name(_player), do: "Team"
end
