# Created by Patrick Schneider on 05.12.2016.
# Copyright (c) 2016,2020,2026 MeetNow! GmbH

defmodule Snowflakex.Worker do
  @moduledoc """
  Worker module for Snowflakex.

  Implements a `GenServer` that is started by the Snowflakex application and
  serializes ID generation for the configured machine id.

  Do not use this directly, call `Snowflakex.new/0` or `Snowflakex.new!/0`
  instead.
  """
  use GenServer
  require Logger

  @max_sequence Snowflakex.max_sequence()

  @doc false
  def start_link(opts) do
    machine_id = Keyword.fetch!(opts, :machine_id)

    unless valid_machine_id?(machine_id) do
      raise ArgumentError,
            "expected :machine_id to be an integer between 0 and " <>
              "#{Snowflakex.max_machine_id()}, got: #{inspect(machine_id)}"
    end

    GenServer.start_link(__MODULE__, machine_id, name: Keyword.get(opts, :name, __MODULE__))
  end

  @doc false
  def valid_machine_id?(machine_id) do
    is_integer(machine_id) and machine_id >= 0 and machine_id <= Snowflakex.max_machine_id()
  end

  @doc false
  # Initial state. The sequence starts out exhausted so that a restarted worker
  # never hands out an ID for the millisecond its predecessor may still have
  # been using.
  def initial_state(machine_id, now) do
    %{machine_id: machine_id, last_ts: now, seq: @max_sequence}
  end

  @doc false
  # Pure state transition, `now` being the current time relative to the
  # Snowflakex epoch in milliseconds.
  def next(%{machine_id: machine_id, last_ts: last_ts, seq: seq} = state, now) do
    cond do
      now < last_ts ->
        {:error, last_ts - now}

      now == last_ts and seq >= @max_sequence ->
        :exhausted

      now == last_ts ->
        {:ok, Snowflakex.compose(now, machine_id, seq + 1), %{state | seq: seq + 1}}

      true ->
        {:ok, Snowflakex.compose(now, machine_id, 0), %{state | last_ts: now, seq: 0}}
    end
  end

  @impl true
  def init(machine_id) do
    {:ok, initial_state(machine_id, timestamp())}
  end

  @impl true
  def handle_call(:new, _from, state) do
    case generate(state) do
      {:ok, id, state} ->
        {:reply, {:ok, id}, state}

      {:error, remaining} ->
        Logger.error(
          "Snowflakex: Clock is moving backwards. " <>
            "Rejecting requests for #{remaining} milliseconds."
        )

        {:reply, {:error, Snowflakex.ClockError.exception(remaining)}, state}
    end
  end

  # Busy-waits for the next millisecond when the sequence is exhausted.
  defp generate(state) do
    case next(state, timestamp()) do
      :exhausted -> generate(state)
      result -> result
    end
  end

  defp timestamp do
    System.system_time(:millisecond) - Snowflakex.epoch()
  end
end
