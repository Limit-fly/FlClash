const DOMAINS: &str = include_str!("../../../../../concord/crates/tunnel/src/google/domains.txt");
const DNS: [&str; 4] = [
    "8.8.8.8",
    "8.8.4.4",
    "2001:4860:4860::8888",
    "2001:4860:4860::8844",
];

fn overlaps(entry: &str) -> bool {
    let entry = entry.trim().to_ascii_lowercase();
    let host = entry.split_once("://").map_or(entry.as_str(), |(_, h)| h);
    let host = if host.starts_with('[') {
        host.trim_start_matches('[')
            .split(']')
            .next()
            .unwrap_or_default()
    } else if host.matches(':').count() == 1 {
        host.split(':').next().unwrap_or_default()
    } else {
        host
    };
    let host = host.trim_end_matches('.');
    if host.is_empty() || host == "<local>" {
        return false;
    }
    if host.ends_with(".*")
        && host[..host.len() - 2]
            .split('.')
            .all(|part| part.parse::<u8>().is_ok())
    {
        return DNS
            .iter()
            .any(|ip| ip.starts_with(host.trim_end_matches('*')));
    }
    let wildcard = host.contains(['*', '?']);
    let suffix = host
        .rsplit(['*', '?'])
        .next()
        .unwrap_or_default()
        .trim_start_matches('.');
    DOMAINS.lines().chain(DNS).any(|domain| {
        suffix == domain
            || suffix
                .strip_suffix(domain)
                .is_some_and(|s| s.ends_with('.'))
            || (wildcard && domain.ends_with(suffix))
    })
}

pub(super) fn filter(entries: &[String]) -> Vec<String> {
    entries
        .iter()
        .filter(|entry| !entry.split([';', ',']).any(overlaps))
        .cloned()
        .collect()
}

pub(super) fn pac(script: &str, port: u16) -> String {
    let domains = DOMAINS.lines().chain(DNS).collect::<Vec<_>>().join(" ");
    format!(
        r#"{script}
;FindProxyForURL = (function(original) {{
  var sites = {{}}, names = "{domains}".split(" ");
  for (var i = 0; i < names.length; i++) sites[names[i]] = true;
  return function(url, host) {{
    var name = host.toLowerCase().replace(/^\[|\]$|\.+$/g, "");
    for (;;) {{
      if (sites[name] === true) return "PROXY 127.0.0.1:{port}";
      var dot = name.indexOf(".");
      if (dot < 0) return original(url, host);
      name = name.substring(dot + 1);
    }}
  }};
}})(FindProxyForURL);
"#
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn google_exceptions_cannot_skip_the_core() {
        for name in [
            "*.google.com",
            "GOOGLE.COM.",
            "*youtube.com",
            "mail.google.com:443",
            "*.com",
            "*",
            "8.8.8.8",
            "[2001:4860:4860::8888]",
        ] {
            assert!(overlaps(name), "{name}");
        }
        for name in [
            "*.local",
            "<local>",
            "localhost",
            "192.168.*",
            "10.*",
            "notgoogle.com",
            "google.com.example.org",
        ] {
            assert!(!overlaps(name), "{name}");
        }
        assert!(filter(&["example.com;*.google.com".into()]).is_empty());
    }

    #[test]
    fn google_pac_has_no_direct_fallback() {
        let script = pac("function FindProxyForURL(){return 'DIRECT';}", 1234);
        assert!(script.contains("return \"PROXY 127.0.0.1:1234\";"));
        assert!(script.contains("return original(url, host)"));
    }
}
