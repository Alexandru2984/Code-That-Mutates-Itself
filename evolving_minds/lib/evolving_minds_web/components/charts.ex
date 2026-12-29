defmodule EvolvingMindsWeb.Charts do
  @moduledoc """
  Server-rendered line charts.

  One axis per chart, direct names at the line ends through the legend, and
  the same numbers as a table. The `Chart` hook adds the crosshair; without
  JavaScript the chart and the table still work.
  """
  use Phoenix.Component

  @width 600
  @height 180

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :rows, :list, required: true, doc: "maps with `:at` (unix seconds) and the series keys"
  attr :series, :list, required: true, doc: "`{key, label, colour}`; colours are CSS classes"
  attr :unit, :string, default: ""

  attr :max, :integer,
    default: nil,
    doc: "top of the scale; defaults to a round number above the data"

  attr :time_format, :string, default: "%H:%M"

  def line_chart(assigns) do
    top = assigns.max || scale_top(assigns.rows, assigns.series)

    assigns =
      assign(assigns,
        top: top,
        width: @width,
        height: @height,
        points: Enum.map(assigns.rows, &point(&1, assigns)),
        lines: Enum.map(assigns.series, &{&1, segments(assigns.rows, elem(&1, 0), top)})
      )

    ~H"""
    <figure class="chart" id={@id} phx-hook="Chart" data-points={Jason.encode!(@points)}>
      <figcaption>
        <span class="chart-title">{@title}</span>
        <span class="legend">
          <span :for={{key, label, colour} <- @series} class={"key #{colour}"}>
            {label} <strong :if={@rows != []}>{List.last(@rows)[key]}{@unit}</strong>
          </span>
        </span>
      </figcaption>
      <p :if={length(@rows) < 2} class="quiet">
        Not enough measurements yet. The first line appears within a few minutes.
      </p>
      <div :if={length(@rows) >= 2} class="plot">
        <svg viewBox={"0 0 #{@width} #{@height}"} preserveAspectRatio="none" aria-hidden="true">
          <line
            :for={part <- [0, 0.5, 1]}
            class="grid"
            x1="0"
            x2={@width}
            y1={y(part * @top, @top)}
            y2={y(part * @top, @top)}
          />
          <%= for {{_, _, colour}, segments} <- @lines, segment <- segments do %>
            <polyline class={"line #{colour}"} points={segment} />
          <% end %>
        </svg>
        <span class="tick tick-top">{@top}{@unit}</span>
        <span class="tick tick-middle">{div(@top, 2)}{@unit}</span>
        <span class="tick tick-bottom">0{@unit}</span>
        <div class="crosshair" hidden></div>
        <div class="chart-tip" hidden></div>
      </div>
      <div :if={length(@rows) >= 2} class="time-axis">
        <span>{label(hd(@rows).at, @time_format)}</span><span>{label(
          List.last(@rows).at,
          @time_format
        )} UTC</span>
      </div>
      <details :if={length(@rows) >= 2} class="data-table">
        <summary>Show as a table</summary>
        <div class="table-scroll" tabindex="0" role="region" aria-label={"#{@title}, table"}>
          <table>
            <thead>
              <tr>
                <th scope="col">Time (UTC)</th>
                <th :for={{_, label, _} <- @series} scope="col">{label}</th>
              </tr>
            </thead>
            <tbody>
              <tr :for={row <- sample(@rows)}>
                <th scope="row">{label(row.at, @time_format)}</th>
                <td :for={{key, _, _} <- @series}>{row[key]}{@unit}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </details>
    </figure>
    """
  end

  defp point(row, assigns) do
    [
      Float.round(x(row, assigns.rows) / @width, 4),
      label(row.at, assigns.time_format)
      | Enum.map(assigns.series, fn {key, name, colour} ->
          [name, "#{row[key]}#{assigns.unit}", colour]
        end)
    ]
  end

  # The world was not measured while it was down, so a gap breaks the line.
  defp segments(rows, key, top) do
    steps = steps(rows)
    usual = steps |> Enum.sort() |> Enum.at(div(length(steps), 2)) || 0

    rows
    |> Enum.chunk_while(
      [],
      fn row, chunk ->
        item = {row.at, "#{Float.round(x(row, rows), 1)},#{y(row[key], top)}"}

        case chunk do
          [{previous, _} | _] when row.at - previous > usual * 3 -> {:cont, chunk, [item]}
          _ -> {:cont, [item | chunk]}
        end
      end,
      &{:cont, &1, []}
    )
    |> Enum.map(fn chunk -> chunk |> Enum.reverse() |> Enum.map_join(" ", &elem(&1, 1)) end)
  end

  defp steps(rows) do
    rows
    |> Enum.map(& &1.at)
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [a, b] -> b - a end)
  end

  defp x(row, [first | _] = rows) do
    (row.at - first.at) / max(List.last(rows).at - first.at, 1) * @width
  end

  defp y(value, top), do: Float.round(@height - 6 - value / max(top, 1) * (@height - 12), 1)

  defp scale_top(rows, series) do
    peak = for(row <- rows, {key, _, _} <- series, do: row[key]) |> Enum.max(fn -> 0 end)
    Enum.find([10, 20, 50, 100, 200, 500, 1000, 5000, 20_000], 100_000, &(&1 >= peak))
  end

  defp sample(rows) do
    every = max(div(length(rows), 48), 1)
    rows |> Enum.reverse() |> Enum.take_every(every)
  end

  defp label(at, format), do: at |> DateTime.from_unix!() |> Calendar.strftime(format)
end
