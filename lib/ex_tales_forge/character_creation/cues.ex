defmodule TalesForge.CharacterCreation.Cues do
  @moduledoc """
  The two optional cues the player may add after the core is agreed:
  `appearance` (looks and clothing) and `personality` (temperament), as short
  prose. They are stored on the draft and copied onto the character by
  `TalesForge.CharacterCreation.Begin` for a later portrait and for the OCEAN
  scales. They never hold a number: the creation GM writes none (a JSON number
  in the reply is rejected by `TalesForge.CharacterCreation.Proposal`).

  Each cue is put on one line, trimmed and cut to #{300} characters here, so
  the server, not the model, bounds what goes back into the prompt on every
  later call. They become the Look and Carry parts.
  """

  alias TalesForge.CharacterCreation.Conversation.Prompt.Recent

  @max 300

  @doc "The most characters one cue keeps (#{@max})."
  @spec max_length() :: pos_integer()
  def max_length, do: @max

  @doc "A cue from a reply: `nil` when missing or blank, else trimmed and cut."
  @spec parse(term()) :: {:ok, String.t() | nil} | {:error, :bad_text}
  def parse(nil), do: {:ok, nil}

  def parse(value) when is_binary(value) do
    case value |> Recent.flat() |> String.slice(0, @max) |> String.trim_trailing() do
      "" -> {:ok, nil}
      cue -> {:ok, cue}
    end
  end

  def parse(_value), do: {:error, :bad_text}
end
