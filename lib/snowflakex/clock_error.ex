# Created by Patrick Schneider on 15.02.2017.
# Copyright (c) 2016,2026 MeetNow! GmbH

defmodule Snowflakex.ClockError do
  @moduledoc """
  The snowflake could not be obtained due to the system clock moving backwards.

  The `:remaining` field holds the number of milliseconds until the clock
  catches up with the last timestamp an ID was generated for.
  """

  @type t :: %__MODULE__{message: String.t(), remaining: pos_integer()}

  defexception [:message, :remaining]

  @impl true
  def exception(remaining) when is_integer(remaining) and remaining > 0 do
    %__MODULE__{
      message: "Clock moved backwards. Refusing to generate an ID for #{remaining} milliseconds.",
      remaining: remaining
    }
  end
end
