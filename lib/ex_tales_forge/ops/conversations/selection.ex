defmodule TalesForge.Ops.Conversations.Selection do
  @moduledoc false

  alias TalesForge.Ops.Conversations.Adventures

  @spec check_adventure(term()) :: :ok | {:error, String.t()}
  def check_adventure(id) do
    if Adventures.known?(id), do: :ok, else: {:error, "Pick an adventure."}
  end

  @spec find_character([map()], term()) :: {:ok, map()} | {:error, String.t()}
  def find_character(characters, id) when is_binary(id) and id != "" do
    case Enum.find(characters, &(&1.id == id)) do
      nil -> {:error, "Pick two characters of the adventure."}
      character -> {:ok, character}
    end
  end

  def find_character(_characters, _id), do: {:error, "Pick two characters of the adventure."}

  @spec check_different(map(), map()) :: :ok | {:error, String.t()}
  def check_different(%{id: id}, %{id: id}),
    do: {:error, "Pick two different characters."}

  def check_different(_first, _second), do: :ok
end
