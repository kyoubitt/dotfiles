//! Where the user's folders are. Tests get an empty home of their own instead, so they never read or change
//! the real settings, favourites, history or bin.
#[cfg(not(test))]
pub use dirs::*;

#[cfg(test)]
pub use in_tests::*;

#[cfg(test)]
mod in_tests {
    use std::path::PathBuf;
    use std::sync::LazyLock;

    static HOME: LazyLock<PathBuf> = LazyLock::new(|| {
        let home = std::env::temp_dir().join(format!("eclipse-test-home-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&home);
        std::fs::create_dir_all(&home).unwrap();
        home.canonicalize().unwrap()
    });

    fn folder(name: &str) -> Option<PathBuf> {
        let path = HOME.join(name);
        std::fs::create_dir_all(&path).ok()?;
        Some(path)
    }

    pub fn home_dir() -> Option<PathBuf> { Some(HOME.clone()) }
    pub fn config_dir() -> Option<PathBuf> { folder(".config") }
    pub fn cache_dir() -> Option<PathBuf> { folder(".cache") }
    pub fn data_dir() -> Option<PathBuf> { folder(".local/share") }
    pub fn data_local_dir() -> Option<PathBuf> { data_dir() }
    pub fn state_dir() -> Option<PathBuf> { folder(".local/state") }
    pub fn runtime_dir() -> Option<PathBuf> { folder("run") }
    pub fn desktop_dir() -> Option<PathBuf> { folder("Desktop") }
    pub fn document_dir() -> Option<PathBuf> { folder("Documents") }
    pub fn download_dir() -> Option<PathBuf> { folder("Downloads") }
    pub fn audio_dir() -> Option<PathBuf> { folder("Music") }
    pub fn picture_dir() -> Option<PathBuf> { folder("Pictures") }
    pub fn public_dir() -> Option<PathBuf> { folder("Public") }
    pub fn template_dir() -> Option<PathBuf> { folder("Templates") }
    pub fn video_dir() -> Option<PathBuf> { folder("Videos") }

    #[test]
    fn tests_never_see_the_real_home() {
        let real = dirs::home_dir().unwrap();
        for dir in [home_dir(), config_dir(), cache_dir(), data_dir(), state_dir(), runtime_dir(), download_dir()] {
            assert!(!dir.unwrap().starts_with(&real));
        }
    }
}
