defmodule TalesForge.World.Perception do
  @moduledoc """
  Owns: What a character sees and hears. Change how far a character sees, for example in fog, here.

  Does not belong here: The turn flow or the GM prompt text (use Game). Character data (use Characters).

  What a character perceives from where the character stands. Perception is
  physics, so it is part of the World area (decision 0015).

  This is the public module. It has two senses and adds no logic:

    * vision (`TalesForge.World.Perception.Vision`): the facts and events
      that the GM and scene prompts can see;
    * hearing (`TalesForge.World.Perception.Hearing`): who hears a spoken
      line, and how clearly. The turn does not use hearing yet.

  The caller gives character data as input. Perception does not call
  Characters internals, except the one read in `visible_world/1`.
  """

  alias TalesForge.Characters.GameCharacter
  alias TalesForge.Game.Schemas.GameSession
  alias TalesForge.World.Perception.{Clarity, Hearing, Listener, Utterance, Vision}

  @doc "The world that the session's player can see (`Vision.visible_world/1`)."
  @spec visible_world(GameSession.t()) :: map()
  defdelegate visible_world(session), to: Vision

  @doc "The location, public facts and player-aware events in `world_state` (`Vision.visible_world/3`)."
  @spec visible_world(map(), [map()], [map()]) :: map()
  defdelegate visible_world(world_state, fronts, events), to: Vision

  @doc "`world_state` with the public facts seen at its location (`Vision.snapshot_public_facts/2`)."
  @spec snapshot_public_facts(map(), [map()]) :: map()
  defdelegate snapshot_public_facts(world_state, fronts), to: Vision

  @doc "`world` without the situation lines that tell hidden events (`Vision.scrub_situation_lines/2`)."
  @spec scrub_situation_lines(map(), [map()]) :: map()
  defdelegate scrub_situation_lines(world, hidden_events), to: Vision

  @doc "The prompt section with the perceived facts (`Vision.format_facts_section/1`)."
  @spec format_facts_section(map()) :: String.t()
  defdelegate format_facts_section(visible), to: Vision

  @doc "How clearly `listener` hears `utterance` (`Hearing.clarity/2`)."
  @spec clarity(Utterance.t(), Listener.t()) :: Clarity.t()
  defdelegate clarity(utterance, listener), to: Hearing

  @doc "The voice level at 1 m in dB (`Hearing.voice_db/2`)."
  @spec voice_db(Utterance.voice(), number()) :: number()
  defdelegate voice_db(voice, ambient_db), to: Hearing

  @doc "The signal-to-noise ratio in dB at the listener's ear (`Hearing.snr_db/2`)."
  @spec snr_db(Utterance.t(), Listener.t()) :: float()
  defdelegate snr_db(utterance, listener), to: Hearing

  @doc "The hearing modifier of a character in dB (`Hearing.modifier/1`)."
  @spec modifier(GameCharacter.t()) :: integer()
  defdelegate modifier(character), to: Hearing

  @doc "The words that a listener caught of `text` (`Hearing.fragment/3`)."
  @spec fragment(String.t(), Clarity.t(), integer()) :: String.t()
  defdelegate fragment(text, clarity, seed), to: Hearing

  @doc "The fragment seed of a listener in a turn (`Hearing.seed/3`)."
  @spec seed(String.t(), non_neg_integer(), String.t()) :: non_neg_integer()
  defdelegate seed(session_id, turn_number, listener_id), to: Hearing
end
