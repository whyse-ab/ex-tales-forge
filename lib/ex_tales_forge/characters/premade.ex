defmodule TalesForge.Characters.Premade do
  @moduledoc """
  The adventure's pre-made player character, offered as "Play as <name>" on
  the creation page, and the game that starts with it (#1268).
  """

  alias TalesForge.Game

  @spec fetch(String.t()) :: map() | nil
  def fetch(adventure_id) when is_binary(adventure_id) do
    dir =
      Path.join([
        :code.priv_dir(:ex_tales_forge),
        "adventures",
        Path.basename(adventure_id),
        "characters"
      ])

    case Path.wildcard(Path.join(dir, "*.json")) do
      [path] -> path |> File.read!() |> Jason.decode!()
      _none -> nil
    end
  end

  @spec prompt_line(String.t()) :: String.t()
  def prompt_line(adventure_id) do
    case fetch(adventure_id) do
      %{"name" => name} when is_binary(name) and name != "" ->
        "The pre-made player character of this adventure is #{name}. The player may play as #{name} or use that name. #{name} is a player character of this adventure."

      _none ->
        ""
    end
  end

  @spec start(String.t() | nil, String.t(), String.t()) :: {:ok, struct()} | {:error, term()}
  def start(owner, adventure_id, title) do
    case fetch(adventure_id) do
      %{"name" => name} ->
        Game.create_session(%{
          owner: owner,
          adventure_id: adventure_id,
          name: "#{title} · #{name}"
        })

      nil ->
        {:error, :no_premade_player_character}
    end
  end
end
