defmodule ErQuiz.Errors do
  @moduledoc """
  Shared error types used across contexts and the web layer.

  Contexts return `{:error, reason}` tuples using these types.
  The web layer maps reasons to HTTP status codes via `ErQuizWeb.FallbackController`.
  """

  @type reason ::
          :bad_request
          | :unauthorized
          | :forbidden
          | :not_found
          | :conflict
          | :unprocessable_entity
          | :internal_server_error

  @type t :: {:error, reason()}
  @type t(details) :: {:error, reason(), details}
end
