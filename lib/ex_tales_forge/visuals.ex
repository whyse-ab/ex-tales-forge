defmodule TalesForge.Visuals do
  @moduledoc """
  Convention-based lookup for served static place images, character portraits
  and prologue chapter plates (decisions 0093 and 0094). Checks
  `priv/static/images/` under the application directory and returns a
  `/images/...` URL, or `nil` when no file exists.
  """

  @extensions [".webp", ".jpg", ".jpeg", ".png"]
  @safe_slug ~r/\A[a-zA-Z0-9_-]+\z/

  @doc """
  The served URL of a place's establishing image, or `nil` when no file exists.

  Checks `priv/static/images/places/<adventure>/<place_id>.<ext>` with
  extensions in order `.webp`, `.jpg`, `.jpeg`, `.png`.
  """
  @spec place_image_url(term(), term(), keyword()) :: String.t() | nil
  def place_image_url(adventure, place_id, opts \\ []) do
    static_url({"places", adventure, place_id}, "", opts)
  end

  @doc """
  The served URL of a character's portrait, or `nil` when no file exists.

  Checks `priv/static/images/characters/<adventure>/<character_id>_portrait.<ext>`
  with extensions in order `.webp`, `.jpg`, `.jpeg`, `.png`.
  """
  @spec portrait_url(term(), term(), keyword()) :: String.t() | nil
  def portrait_url(adventure, character_id, opts \\ []) do
    static_url({"characters", adventure, character_id}, "_portrait", opts)
  end

  @doc """
  The served URL of a prologue chapter plate, or `nil` when no file exists.

  Checks `priv/static/images/prologue/<adventure>/<slug>.<ext>` with
  extensions in order `.webp`, `.jpg`, `.jpeg`, `.png`.
  """
  @spec prologue_plate_url(term(), term(), keyword()) :: String.t() | nil
  def prologue_plate_url(adventure, slug, opts \\ []) do
    static_url({"prologue", adventure, slug}, "", opts)
  end

  @doc """
  Returns an explicit non-empty portrait URL, or resolves by convention from
  `adventure` and `character_id`.
  """
  @spec portrait_for(term(), term(), term()) :: String.t() | nil
  def portrait_for(explicit, _adventure, _character_id)
      when is_binary(explicit) and explicit != "",
      do: explicit

  def portrait_for(_explicit, adventure, character_id),
    do: portrait_url(adventure, character_id)

  @doc """
  The served image URL of `place_id` for a game's `world_state`, falling
  back to `fallback` when no static file exists.
  """
  @spec place_for_world(map() | nil, term(), String.t() | nil) :: String.t() | nil
  def place_for_world(world_state, place_id, fallback \\ nil) do
    adventure_id = if is_map(world_state), do: Map.get(world_state, "adventure_id")
    place_image_url(adventure_id, place_id) || non_empty(fallback)
  end

  @doc """
  The served image URL of the game's current place, falling back to a
  preloaded `scenes` row when present.
  """
  @spec place_for_game(map()) :: String.t() | nil
  def place_for_game(game) do
    world = game.world_state || %{}
    place_id = Map.get(world, "location_id")
    place_for_world(world, place_id, scene_image_url(Map.get(game, :scenes), place_id))
  end

  defp scene_image_url(scenes, place_id) when is_list(scenes) do
    scenes
    |> Enum.find(&(&1.location_id == place_id))
    |> case do
      %{image_url: url} -> non_empty(url)
      _ -> nil
    end
  end

  defp scene_image_url(_scenes, _place_id), do: nil

  defp non_empty(url) when is_binary(url) and url != "", do: url
  defp non_empty(_url), do: nil

  defp static_url({kind, adventure, slug}, suffix, opts) do
    if safe_slug?(adventure) and safe_slug?(slug) do
      lookup(images_dir(opts), [kind, adventure], slug <> suffix)
    end
  end

  defp lookup(root, segments, stem) do
    Enum.find_value(@extensions, fn ext ->
      file = stem <> ext

      if File.regular?(Path.join([root | segments] ++ [file])) do
        "/" <> Path.join(["images" | segments] ++ [file])
      end
    end)
  end

  defp images_dir(opts) do
    Keyword.get_lazy(opts, :images_dir, fn ->
      Application.get_env(:ex_tales_forge, :visuals_images_dir) ||
        Application.app_dir(:ex_tales_forge, "priv/static/images")
    end)
  end

  defp safe_slug?(value) when is_binary(value), do: Regex.match?(@safe_slug, value)
  defp safe_slug?(_value), do: false
end
