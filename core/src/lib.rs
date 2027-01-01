//! The thinking part of Bijou. It never opens a connection, reads a clock or writes a file:
//! Swift asks, the core answers with what to do or show.

/// The version of the core, so the app can show which one it was built with.
#[must_use]
pub fn version() -> &'static str {
    env!("CARGO_PKG_VERSION")
}

#[cfg(test)]
mod tests {
    use super::version;

    #[test]
    fn version_has_three_numeric_parts() {
        let parts: Vec<u32> = version().split('.').map(|p| p.parse().unwrap()).collect();
        assert_eq!(parts.len(), 3);
    }
}
