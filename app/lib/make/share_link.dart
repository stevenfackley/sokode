/// The web share link for [code]: the page the app was served from, with the
/// code as the URL fragment (`<origin>/#<code>`).
///
/// The fragment never reaches the server (spec §5), so it must stay a
/// fragment — never a query parameter. Any query or fragment already on
/// [page] is dropped; the path is kept so a build served from a sub-path
/// still links to itself.
Uri shareLinkFor(Uri page, String code) => Uri(
  scheme: page.scheme,
  host: page.host,
  port: page.hasPort ? page.port : null,
  path: page.path.isEmpty ? '/' : page.path,
  fragment: code,
);
