// Home's notice (views/notice.rb): which of the rendered notices to show, and the session cookie that
// remembers the ones dismissed. The notice controller calls these; spec/js/notice_test.mjs tests them
// under node. Ids are a notice's key and a digest of its text ([a-z0-9-]): one that changes is a new
// id, and comes back.

export const KEEP = 20
const ID = /^[a-z0-9-]+$/

// The dismissed ids in a document.cookie string, under name (Anfs::Notices.dismissed reads the same)
export function dismissedIds(cookies, name) {
  const pair = String(cookies ?? "")
    .split(";")
    .map((part) => part.trim())
    .find((part) => part.startsWith(`${name}=`))
  if (!pair) return []
  return pair.slice(name.length + 1).split(".").filter((id) => ID.test(id)).slice(-KEEP)
}

// The cookie to set once id is dismissed: a session cookie (no expiry), the last KEEP ids
export function dismissCookie(cookies, name, id) {
  const ids = dismissedIds(cookies, name).filter((kept) => kept !== id)
  if (ID.test(id)) ids.push(id)
  return `${name}=${ids.slice(-KEEP).join(".")}; path=/; samesite=strict`
}

// The id to show: the first, in order, not dismissed; null when every one is
export function shownId(ids, dismissed) {
  return ids.find((id) => !dismissed.includes(id)) ?? null
}
