# Created by Patrick Schneider on 05.12.2016.
# Copyright (c) 2016,2020,2026 MeetNow! GmbH

defmodule Snowflakex do
  @moduledoc """
  Generates unique, roughly time-ordered 64-bit ID numbers ("snowflakes")
  without coordination between nodes.

  Snowflakex is modeled after Twitter's Snowflake. Every ID is a positive
  integer composed of (from most to least significant bit):

    * 1 unused sign bit, always `0`
    * 41 bits timestamp in milliseconds since the Snowflakex epoch
      (`2016-12-05T08:51:41.749Z`), which lasts for about 69 years
    * 10 bits machine id, allowing up to 1024 generating nodes
    * 12 bits sequence number, allowing up to 4096 IDs per millisecond and node

  ## Configuration

  Every node generating IDs needs a machine id between `0` and `1023` that is
  unique among all nodes:

      config :snowflakex, machine_id: 123

  The application refuses to start without a valid machine id.

  ## Usage

      iex> {:ok, id} = Snowflakex.new()
      iex> is_integer(id)
      true

  """

  @timestamp_bits 41
  @machine_id_bits 10
  @sequence_bits 12

  @epoch 1_480_927_901_749
  @max_machine_id Bitwise.bsl(1, @machine_id_bits) - 1
  @max_sequence Bitwise.bsl(1, @sequence_bits) - 1
  @max_relative_timestamp Bitwise.bsl(1, @timestamp_bits) - 1
  @max_timestamp @epoch + @max_relative_timestamp

  @typedoc "A snowflake ID, a non-negative integer of at most 63 bits."
  @type t :: non_neg_integer()

  @typedoc "The components of a snowflake, as returned by `decompose/1`."
  @type components :: %{
          timestamp: integer(),
          machine_id: 0..1023,
          sequence: 0..4095
        }

  @doc """
  Obtains a new snowflake.

  Returns `{:ok, snowflake}` or `{:error, message}`, the latter only when the
  system clock moved backwards since the last ID was generated.

  ## Examples

      iex> {:ok, id} = Snowflakex.new()
      iex> id > 0
      true

  """
  @spec new() :: {:ok, t()} | {:error, String.t()}
  def new do
    case GenServer.call(Snowflakex.Worker, :new) do
      {:ok, snowflake} -> {:ok, snowflake}
      {:error, %Snowflakex.ClockError{message: message}} -> {:error, message}
    end
  end

  @doc """
  Obtains a new snowflake.

  Raises `Snowflakex.ClockError` when the system clock moved backwards since
  the last ID was generated.

  ## Examples

      iex> id = Snowflakex.new!()
      iex> id > 0
      true

  """
  @spec new!() :: t()
  def new! do
    case GenServer.call(Snowflakex.Worker, :new) do
      {:ok, snowflake} -> snowflake
      {:error, %Snowflakex.ClockError{} = error} -> raise error
    end
  end

  @doc """
  Splits a snowflake into its components.

  The `:timestamp` is given in milliseconds since the Unix epoch and can be
  converted with `DateTime.from_unix!(timestamp, :millisecond)`.

  ## Examples

      iex> Snowflakex.decompose(4_194_476_039)
      %{timestamp: 1_480_927_902_749, machine_id: 42, sequence: 7}

      iex> id = Snowflakex.new!()
      iex> %{machine_id: 42} = Snowflakex.decompose(id)

  """
  @spec decompose(t()) :: components()
  def decompose(snowflake) when is_integer(snowflake) and snowflake >= 0 do
    <<0::1, timestamp::@timestamp_bits, machine_id::@machine_id_bits, sequence::@sequence_bits>> =
      <<snowflake::64>>

    %{timestamp: timestamp + @epoch, machine_id: machine_id, sequence: sequence}
  end

  @doc """
  Returns the Snowflakex epoch in milliseconds since the Unix epoch.

  ## Examples

      iex> Snowflakex.epoch() |> DateTime.from_unix!(:millisecond)
      ~U[2016-12-05 08:51:41.749Z]

  """
  @spec epoch() :: pos_integer()
  def epoch, do: @epoch

  @doc """
  Returns the highest machine id that can be configured.

  ## Examples

      iex> Snowflakex.max_machine_id()
      1023

  """
  @spec max_machine_id() :: 1023
  def max_machine_id, do: @max_machine_id

  @doc """
  Returns the highest sequence number, which is the number of IDs a node can
  generate within one millisecond minus one.

  ## Examples

      iex> Snowflakex.max_sequence()
      4095

  """
  @spec max_sequence() :: 4095
  def max_sequence, do: @max_sequence

  @doc """
  Returns the latest timestamp an ID can represent, in milliseconds since the
  Unix epoch.

  ## Examples

      iex> Snowflakex.max_timestamp() |> DateTime.from_unix!(:millisecond)
      ~U[2086-08-12 00:39:17.300Z]

  """
  @spec max_timestamp() :: pos_integer()
  def max_timestamp, do: @max_timestamp

  @doc """
  Builds a snowflake from its components.

  Note that `timestamp` is given in milliseconds *since the Snowflakex epoch*
  (see `epoch/0`), not since the Unix epoch. This is the inverse of
  `decompose/1` apart from that offset. Use `lower_bound/1` and `upper_bound/1`
  to build IDs from a Unix timestamp.

  `timestamp` must be between `0` and `max_timestamp() - epoch()`, `machine_id`
  between `0` and `max_machine_id/0` and `sequence` between `0` and
  `max_sequence/0`. Raises `FunctionClauseError` otherwise.

  ## Examples

      iex> Snowflakex.compose(1000, 42, 7)
      4194476039

      iex> Snowflakex.compose(1000, 42, 7) |> Snowflakex.decompose()
      %{timestamp: 1_480_927_902_749, machine_id: 42, sequence: 7}

      iex> Snowflakex.compose(0, 0, 4096)
      ** (FunctionClauseError) no function clause matching in Snowflakex.compose/3

  """
  @spec compose(non_neg_integer(), 0..1023, 0..4095) :: t()
  def compose(timestamp, machine_id, sequence)
      when is_integer(timestamp) and timestamp >= 0 and timestamp <= @max_relative_timestamp and
             is_integer(machine_id) and machine_id >= 0 and machine_id <= @max_machine_id and
             is_integer(sequence) and sequence >= 0 and sequence <= @max_sequence do
    <<snowflake::64>> =
      <<0::1, timestamp::@timestamp_bits, machine_id::@machine_id_bits, sequence::@sequence_bits>>

    snowflake
  end

  @doc """
  Returns the time a snowflake was created at, in milliseconds since the Unix
  epoch.

  ## Examples

      iex> Snowflakex.timestamp(4_194_476_039)
      1_480_927_902_749

  """
  @spec timestamp(t()) :: integer()
  def timestamp(snowflake), do: decompose(snowflake).timestamp

  @doc """
  Returns the time a snowflake was created at as a `DateTime` with millisecond
  precision.

  ## Examples

      iex> Snowflakex.to_datetime(4_194_476_039)
      ~U[2016-12-05 08:51:42.749Z]

  """
  @spec to_datetime(t()) :: DateTime.t()
  def to_datetime(snowflake), do: DateTime.from_unix!(timestamp(snowflake), :millisecond)

  @doc """
  Returns the lowest possible snowflake of the given millisecond, that is the
  one with machine id `0` and sequence `0`.

  Accepts milliseconds since the Unix epoch or a `DateTime`, which is
  truncated to the millisecond. The time must not be before the Snowflakex
  epoch (`epoch/0`) or after `max_timestamp/0`, otherwise a
  `FunctionClauseError` is raised.

  Every snowflake created at or after the given time is greater than or equal
  to the result, so it is the inclusive start of an ID range.

  ## Examples

      iex> Snowflakex.lower_bound(1_480_927_902_749)
      4194304000

      iex> Snowflakex.lower_bound(~U[2016-12-05 08:51:42.749Z])
      4194304000

      iex> Snowflakex.lower_bound(Snowflakex.epoch())
      0

      iex> Snowflakex.lower_bound(Snowflakex.epoch() - 1)
      ** (FunctionClauseError) no function clause matching in Snowflakex.lower_bound/1

  """
  @spec lower_bound(integer() | DateTime.t()) :: t()
  def lower_bound(%DateTime{} = datetime), do: lower_bound(unix_ms(datetime))

  def lower_bound(unix_ms) when is_integer(unix_ms) and unix_ms in @epoch..@max_timestamp//1 do
    compose(unix_ms - @epoch, 0, 0)
  end

  @doc """
  Returns the highest possible snowflake of the given millisecond, that is the
  one with the maximum machine id and the maximum sequence.

  Accepts milliseconds since the Unix epoch or a `DateTime`, which is
  truncated to the millisecond. The time must not be before the Snowflakex
  epoch (`epoch/0`) or after `max_timestamp/0`, otherwise a
  `FunctionClauseError` is raised.

  Every snowflake created at or before the given time is less than or equal
  to the result, so it is the inclusive end of an ID range. To get the
  exclusive end of a time range, use `lower_bound/1` of the end time instead.

  ## Examples

      iex> Snowflakex.upper_bound(1_480_927_902_749)
      4198498303

      iex> Snowflakex.upper_bound(~U[2016-12-05 08:51:42.749Z])
      4198498303

      iex> Snowflakex.upper_bound(Snowflakex.max_timestamp())
      9223372036854775807

      iex> Snowflakex.upper_bound(Snowflakex.max_timestamp() + 1)
      ** (FunctionClauseError) no function clause matching in Snowflakex.upper_bound/1

  """
  @spec upper_bound(integer() | DateTime.t()) :: t()
  def upper_bound(%DateTime{} = datetime), do: upper_bound(unix_ms(datetime))

  def upper_bound(unix_ms) when is_integer(unix_ms) and unix_ms in @epoch..@max_timestamp//1 do
    compose(unix_ms - @epoch, @max_machine_id, @max_sequence)
  end

  defp unix_ms(datetime), do: DateTime.to_unix(datetime, :millisecond)
end
