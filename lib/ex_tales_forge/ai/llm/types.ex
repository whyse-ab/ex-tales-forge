defmodule TalesForge.AI.LLM.Endpoint do
  @moduledoc """
  Where an OpenAI-compatible call of `TalesForge.AI.LLM` goes: the base URL and
  the API key.
  """

  @enforce_keys [:base_url, :api_key]
  defstruct [:base_url, :api_key]

  @type t :: %__MODULE__{base_url: String.t(), api_key: String.t()}
end

defmodule TalesForge.AI.LLM.Request do
  @moduledoc """
  One model call on its way through `TalesForge.AI.LLM`: the model, the
  messages, the temperature and the call options (`:tier`, `:session_id`,
  `:turn_number`, `:max_tokens`, `:response_format`, `:stream`, `:on_text`,
  `:variant`, ...).
  """

  @enforce_keys [:model, :messages, :temperature]
  defstruct [:model, :messages, :temperature, opts: []]

  @type t :: %__MODULE__{
          model: String.t(),
          messages: [map()],
          temperature: number(),
          opts: keyword()
        }
end

defmodule TalesForge.AI.LLM.GmTurn do
  @moduledoc """
  One GM call (`TalesForge.AI.LLM.complete_turn/1`): the prompt `messages`
  (from `TalesForge.AI.Prompt.Assemble.gm_messages/3`), the `player_action`, the
  resolved `handler`, the `turn_number` and the call `opts` (`:session_id`,
  `:on_text`, `:variant`).
  """

  alias TalesForge.Turn.Structs.HandlerResult
  alias TalesForge.Turn.Structs.PlayerAction

  @enforce_keys [:player_action, :handler]
  defstruct [:player_action, :handler, messages: [], turn_number: 0, opts: []]

  @type t :: %__MODULE__{
          messages: [map()],
          player_action: PlayerAction.t(),
          handler: HandlerResult.t(),
          turn_number: integer(),
          opts: keyword()
        }
end
