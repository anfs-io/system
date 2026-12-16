// What a kind page's filter asks of the server (anfs-i1rk): the server filters and pages the list
// (Views::Panel, Anfs::Pager), so once the words or Show all differ from what the page was rendered
// with (the panel's data-query and data-all), the page is fetched again with them, from page 1.
// spec/js/filter_test.mjs tests it under node.

// The words, as the server splits them
export function normalize(query) {
  return query.toLowerCase().split(/\s+/).filter(Boolean).join(" ")
}

// The address to fetch, or null when the page already shows this filter. server: { query, all }
export function refetch(href, query, all, server) {
  if (normalize(query) === normalize(server.query ?? "") && all === (server.all === "1")) return null
  const url = new URL(href)
  const trimmed = query.trim()
  trimmed ? url.searchParams.set("q", trimmed) : url.searchParams.delete("q")
  all ? url.searchParams.set("all", "1") : url.searchParams.delete("all")
  url.searchParams.delete("page")
  return url.toString()
}

// The count beside the filter: the server's when the page shows this filter, else the page's own
export function countText(shown, total) {
  return shown < total ? `${shown} of ${total}` : `${shown}`
}
