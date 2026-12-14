defmodule TalesForge.Ops.WorkflowClient do
  @moduledoc """
  The client that the product app uses to send data to Workflow. The
  product app sends only work-log turn events.

  The adapter does the I/O. `TalesForge.Ops.WorkflowClient.Http` posts to the
  Workflow app's route `POST /internal/workflow/work-log/turns`. The config
  `:ex_tales_forge, :workflow_client, adapter:` selects the adapter
  (`TalesForge.Ops.WorkflowClient.Adapter`). The default is the HTTP adapter.

  `TalesForge.Workers.PushWorkLogTurn` calls this client. The turn queues
  that job in its own transaction, so the turn makes no HTTP call.
  """

  alias TalesForge.Ops.WorkflowClient.Adapter

  @doc "The adapter in use."
  @spec adapter() :: module()
  def adapter do
    Application.get_env(:ex_tales_forge, :workflow_client, [])[:adapter] ||
      TalesForge.Ops.WorkflowClient.Http
  end

  @doc "Sends one turn event with the adapter in use."
  @spec push_turn(Adapter.turn_event()) :: :ok | {:error, term()}
  def push_turn(event), do: adapter().push_turn(event)
end

defmodule TalesForge.Ops.WorkflowClient.Http do
  @moduledoc """
  The HTTP adapter of `TalesForge.Ops.WorkflowClient`. It posts the turn event
  to `POST /internal/workflow/work-log/turns`
  (`TalesForgeWeb.WorkflowWorkLogController`).

  - Base URL: config `:ex_tales_forge, :workflow_client, base_url:`.
  - Token: the secret `WORKFLOW_API_TOKEN` as a bearer token (config
    `:ex_tales_forge, :workflow_api, token:`).
  - 5 s timeout and no retries in the request. The Oban job retries.
  """

  @behaviour TalesForge.Ops.WorkflowClient.Adapter

  @path "/internal/workflow/work-log/turns"
  @timeout_ms 5_000

  @impl TalesForge.Ops.WorkflowClient.Adapter
  def push_turn(event) do
    with {:url, url} when is_binary(url) <- {:url, base_url()},
         {:token, token} when is_binary(token) <- {:token, token()} do
      post(String.trim_trailing(url, "/") <> @path, event, token)
    else
      {:url, _} -> {:error, :no_base_url}
      {:token, _} -> {:error, :no_token}
    end
  end

  defp post(url, event, token) do
    case Req.post(
           [
             url: url,
             json: event,
             auth: {:bearer, token},
             receive_timeout: @timeout_ms,
             connect_options: [timeout: @timeout_ms],
             retry: false,
             redirect: false
           ] ++ Application.get_env(:ex_tales_forge, :workflow_client_req_options, [])
         ) do
      {:ok, %Req.Response{status: 200}} -> :ok
      {:ok, %Req.Response{status: status}} -> {:error, {:status, status}}
      {:error, reason} -> {:error, reason}
    end
  end

  defp base_url,
    do: Application.get_env(:ex_tales_forge, :workflow_client, [])[:base_url]

  defp token do
    case Application.get_env(:ex_tales_forge, :workflow_api, [])[:token] do
      token when is_binary(token) and token != "" -> token
      _ -> nil
    end
  end
end

defmodule TalesForge.Ops.WorkflowClient.Adapter do
  @moduledoc """
  The behaviour of a `TalesForge.Ops.WorkflowClient` adapter
  (`TalesForge.Ops.WorkflowClient.Http`). A leaf: the adapters and the client
  both depend on it.
  """

  @typedoc "One work-log turn event, with string keys: founder, ref, at, app."
  @type turn_event :: %{required(String.t()) => String.t()}

  @doc "Sends one turn event. `:ok` when Workflow has it."
  @callback push_turn(turn_event()) :: :ok | {:error, term()}
end
