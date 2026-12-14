defmodule TalesForge.Characters.Creation.FillTest do
  @moduledoc """
  `TalesForge.Characters.Creation.Fill`: what is blank, what a reply writes, and
  what it never writes. Pure: no model, no page.
  """
  use ExUnit.Case, async: true

  doctest TalesForge.Characters.Creation.Fill

  alias TalesForge.Characters.Creation, as: CC
  alias TalesForge.Characters.Creation.{Conversation, Declined, Draft, Fill, Parts}
  alias TalesForge.Characters.Creation.Parts.Part

  defp part(value, by, turn \\ 1), do: %Part{value: value, set_by: by, words: nil, turn: turn}

  @core for {key, value} <- [
              {"name", "Senn"},
              {"sex", "male"},
              {"people", "human"},
              {"class", "warrior"},
              {"origin", "miner"}
            ],
            into: %{},
            do: {key, %Part{value: value, set_by: :player, words: nil, turn: 1}}

  defp draft(extra \\ %{}, declined \\ %{}) do
    {:ok, talk} = Conversation.player_says(Conversation.new("tin_valley"), "Senn, a miner.")

    %Draft{
      CC.new("tin_valley")
      | parts: Map.merge(@core, extra),
        declined: declined,
        conversation: talk
    }
  end

  @reply %{
    "appearance" => "Broad, in a grey cloak.",
    "personality" => "Quiet in company.",
    "paragraph" => "Senn came off the west road."
  }

  describe "blanks/1 and needed?/1" do
    test "every fillable part with no part is blank, in page order" do
      assert Fill.blanks(draft()) == ~w(look carry paragraph)
      assert Fill.needed?(draft())
    end

    test "a part with a value is not blank, whoever set it" do
      d =
        draft(%{
          "look" => part("A scar.", :player),
          "carry" => part("Wary.", :gm)
        })

      assert Fill.blanks(d) == ["paragraph"]
    end

    test "the name, people, class and origin are never fillable" do
      refute Enum.any?(Fill.keys(), &(&1 in ~w(name people class origin)))
    end

    test "nothing is needed before the tale can begin, or when nothing is blank" do
      refute Fill.needed?(%{draft() | parts: Map.delete(draft().parts, "origin")})

      full =
        draft(%{
          "look" => part("A scar.", :player),
          "carry" => part("Wary.", :gm),
          "paragraph" => part("Story.", :gm)
        })

      refute Fill.needed?(full)
    end

    test "a declined key or a player clear is not blank, even with no part" do
      assert Fill.blanks(draft(%{}, %{"look" => ["Bald."]})) == ~w(carry paragraph)

      refute Fill.needed?(%{
               draft()
               | declined: %{
                   "look" => ["Bald."],
                   "carry" => ["Wary"],
                   "paragraph" => ["x"]
                 }
             })

      cleared =
        Declined.put_all(
          draft(%{"look" => part("A scar.", :player)}),
          [{"look", :clear, nil}],
          {:player, 2}
        )

      assert "look" in cleared.cleared
      refute Map.has_key?(cleared.parts, "look")
      assert Fill.blanks(cleared) == ~w(carry paragraph)
    end

    test "writing a value removes that key from cleared, so a later clear is a new choice" do
      cleared =
        Declined.put_all(
          draft(%{"look" => part("A scar.", :player)}),
          [{"look", :clear, nil}],
          {:player, 2}
        )

      assert "look" in cleared.cleared
      written = Declined.put_all(cleared, [{"look", "Tall.", "tall"}], {:player, 3})
      refute "look" in written.cleared
      assert Fill.blanks(written) == ~w(carry paragraph)
    end
  end

  describe "write/2" do
    test "writes each blank part as the GM's, stamped with the player turn" do
      {filled, keys} = Fill.write(draft(), @reply)

      assert keys == ~w(look carry paragraph)
      assert filled.parts["look"] == part("Broad, in a grey cloak.", :gm)
      assert Parts.value(filled.parts, "paragraph") == "Senn came off the west road."
      assert filled.declined == %{}
    end

    test "never replaces a part the player or a tweak set, even when the reply holds it" do
      mine = %{"look" => part("A scar.", :player), "carry" => part("Wary.", :tweak)}
      {filled, keys} = Fill.write(draft(mine), @reply)

      assert filled.parts["look"] == mine["look"]
      assert filled.parts["carry"] == mine["carry"]
      assert keys == ~w(paragraph)
    end

    test "never replaces a GM part either: only blanks are filled" do
      gm = %{"look" => part("The first look.", :gm)}
      {filled, keys} = Fill.write(draft(gm), @reply)

      assert filled.parts["look"] == gm["look"]
      refute "look" in keys
    end

    test "drops a value the player declined, and keeps the rest" do
      declined = %{"look" => ["broad, in a grey cloak"]}
      {filled, keys} = Fill.write(draft(%{}, declined), @reply)

      refute Map.has_key?(filled.parts, "look")
      assert keys == ~w(carry paragraph)
      assert filled.declined == declined
    end

    test "a value the player cleared and then declined is never written again" do
      d = draft(%{"look" => part("Bald.", :gm)})

      {:ok, cleared} =
        {"look", :clear, nil} |> then(&{:ok, Declined.put_all(d, [&1], {:player, 2})})

      assert cleared.declined["look"] == ["Bald."]
      {filled, keys} = Fill.write(cleared, %{"appearance" => "A different coat."})
      refute Map.has_key?(filled.parts, "look")
      refute "look" in keys
    end

    test "the fill never sets the sex, even from a reply that holds one" do
      bare = %{draft() | parts: Map.delete(draft().parts, "sex")}

      {filled, keys} =
        Fill.write(bare, Map.merge(@reply, %{"sex" => "male", "pronouns" => "she/her"}))

      assert keys == ~w(look carry paragraph)
      refute Map.has_key?(filled.parts, "sex")
      refute Map.has_key?(filled.parts, "pronouns")
      refute "sex" in Fill.keys()
      # No sex, no Begin: nothing to fill yet.
      refute Fill.needed?(bare)
    end

    test "unusable values are skipped: blanks, wrong types, unknown keys" do
      reply = %{
        "pronouns" => "she/her",
        "appearance" => "   ",
        "personality" => 12,
        "paragraph" => "A tale.",
        "str" => "strong",
        "name" => "Mallory"
      }

      {filled, keys} = Fill.write(draft(), reply)

      assert keys == ["paragraph"]
      assert Map.keys(filled.parts) -- Map.keys(draft().parts) == ["paragraph"]
      assert filled.parts["name"] == @core["name"]
    end

    test "a text is put on one line and cut" do
      {filled, _keys} =
        Fill.write(draft(), %{"appearance" => "Tall,\nthin.   " <> String.duplicate("x", 400)})

      look = Parts.value(filled.parts, "look")

      refute look =~ "\n"
      assert String.length(look) <= 300
    end

    test "a reply that is not a map writes nothing" do
      d = draft()
      assert Fill.write(d, nil) == {d, []}
      assert Fill.write(d, "text") == {d, []}
      assert Fill.write(d, %{}) == {d, []}
    end
  end

  describe "request/1 and schema/1" do
    test "the request carries the blanks, the declined values and at most the recent turns" do
      request = Fill.request(draft(%{"look" => part("A scar.", :player)}, %{"carry" => ["Wary"]}))

      assert request.blanks == ~w(paragraph)
      assert request.declined == %{"carry" => ["Wary"]}
      assert request.adventure_id == "tin_valley"
      assert length(request.turns) <= 6
    end

    test "the schema asks for the blank parts only, as required strings" do
      schema = Fill.schema(~w(look carry))

      assert schema["required"] == ["appearance", "personality"]
      props = Map.new(schema["properties"].values)
      assert Map.keys(props) |> Enum.sort() == ["appearance", "personality"]
      assert props["personality"] == %{"type" => "string"}
      refute Jason.encode!(schema) =~ "null"
      refute Jason.encode!(schema) =~ "number"
    end
  end

  describe "failure/1" do
    test "gives a type and an HTTP status, never a body" do
      for {reason, expected} <- [
            {{:api_error, 401, "body"}, {:auth, 401}},
            {{:api_error, 429, "body"}, {:http_error, 429}},
            {{:api_error, 500, %{"error" => "x"}}, {:server_error, 500}},
            {%{reason: :timeout}, {:timeout, nil}},
            {:timeout, {:timeout, nil}},
            {{:spend_cap, :day}, {:spend_cap, nil}},
            {:invalid_json, {:invalid_reply, nil}},
            {:missing_api_key, {:no_key, nil}},
            {:script_ended, {:error, nil}},
            {%RuntimeError{message: "secret words"}, {:error, nil}}
          ] do
        assert Fill.failure(reason) == expected
      end
    end

    test "the timeout is ten seconds" do
      assert Fill.timeout_ms() == 10_000
    end
  end
end
