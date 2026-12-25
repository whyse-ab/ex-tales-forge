defmodule TalesForge.Game.Chronicle.Cast do
  @moduledoc """
  The session's characters on the chronicle (`TalesForge.Game.Chronicle`,
  #920). A character's chronicle id is its row id (decision 0027). Here the
  game finds the player, a seller by slug, the stock of people by slug, and
  the goods of the play sheet. The goods come only from the chronicle, never
  from the character row.
  """

  import Ecto.Query

  alias TalesForge.Characters.Schemas.GameCharacter
  alias TalesForge.Game.Chronicle
  alias TalesForge.Game.Chronicle.Facts
  alias TalesForge.Game.Chronicle.Pricing
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.Repo
  alias TalesForge.World.Coins

  @doc """
  `session` with the inventory and the coins of its player character from
  the chronicle (#920). The game reads goods only from here, never from the
  character row.
  """
  @spec put_goods(GameSession.t()) :: GameSession.t()
  def put_goods(%GameSession{} = session),
    do: %{
      session
      | world_state:
          put_goods(session.world_state, Chronicle.load(session.id), player(session.id))
    }

  @doc """
  `world` with the goods of the player character `player` (its chronicle id,
  `player/1`) from the chronicle `rows` (#930).
  """
  @spec put_goods(map() | nil, [Chronicle.row()], Ecto.UUID.t() | nil) :: map() | nil
  def put_goods(%{"character" => %{} = sheet} = world, rows, player) when is_list(rows),
    do: %{world | "character" => Map.merge(sheet, sheet(rows, player))}

  def put_goods(world, rows, _player) when is_list(rows), do: world

  @doc """
  The stock of the people `slugs` of the session, by slug, from the chronicle
  (with prices). A slug with no character is left out.
  """
  @spec stock(Ecto.UUID.t(), [String.t()]) :: %{String.t() => [map()]}
  def stock(session_id, slugs) do
    rows = Chronicle.load(session_id)
    buyer = player(session_id)

    from(c in GameCharacter,
      where: c.game_session_id == ^session_id and c.slug in ^slugs,
      select: {c.slug, c.id}
    )
    |> Repo.all()
    |> Map.new(fn {slug, id} -> {slug, priced(rows, id, buyer)} end)
  end

  @doc "The chronicle id of the person `slug` of the session when it has goods for sale, else nil."
  @spec seller(Ecto.UUID.t(), String.t()) :: Ecto.UUID.t() | nil
  def seller(session_id, slug) do
    id =
      Repo.one(
        from c in GameCharacter,
          where: c.game_session_id == ^session_id and c.slug == ^slug,
          select: c.id
      )

    if id && Facts.items_for_sale(Chronicle.load(session_id), id) != [], do: id
  end

  @doc "The chronicle id of the session's player character: its row id, or nil."
  @spec player(Ecto.UUID.t()) :: Ecto.UUID.t() | nil
  def player(session_id) do
    Repo.one(
      from c in GameCharacter,
        where: c.game_session_id == ^session_id and c.controller in ~w(player bot),
        order_by: [asc: c.slug],
        limit: 1,
        select: c.id
    )
  end

  @doc "The goods of every person of the session's chronicle, by character id, as a sheet holds them."
  @spec goods(Ecto.UUID.t()) :: %{String.t() => map()}
  def goods(session_id) do
    rows = Chronicle.load(session_id)
    Map.new(Facts.people(rows), &{&1, sheet(rows, &1)})
  end

  # The goods of `who` as a character sheet holds them: "inventory", each
  # stack with its id, name, quantity and copper value, and "coins".
  defp sheet(rows, who) do
    %{
      "inventory" => Enum.map(Facts.inventory(rows, who), &sheet_item(rows, &1)),
      "coins" => Coins.add_coins(%{}, Facts.purse(rows, who))
    }
  end

  # The stock of `seller` as a sheet holds it, with "price_copper" when it has one.
  # The stock is in the seller's stock container (#990).
  defp priced(rows, seller, buyer) do
    for item <- Enum.map(Facts.stock(rows, seller), &sheet_item(rows, &1)) do
      if price = Pricing.price(rows, {seller, buyer}, item["id"]),
        do: Map.put(item, "price_copper", price),
        else: item
    end
  end

  defp sheet_item(rows, %{id: id, name: name, quantity: quantity}) do
    item = %{"id" => id, "name" => name, "quantity" => quantity}
    if value = Facts.value(rows, id), do: Map.put(item, "copper_value", value), else: item
  end
end
