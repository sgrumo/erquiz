defmodule ErQuizWeb.ChannelCase do
  @moduledoc """
  This module defines the test case to be used by channel tests.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import Phoenix.ChannelTest
      import ErQuizWeb.ChannelCase
      import ErQuiz.Factory

      @endpoint ErQuizWeb.Endpoint
    end
  end

  setup tags do
    ErQuiz.DataCase.setup_sandbox(tags)
    :ok
  end
end
