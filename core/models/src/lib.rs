//! Model management: manifest, integrity check, cache. Downloading is the app's only network use
//! and is added in Phase 1 (resumable, behind a `download` feature); manual import always works.
use std::fs::{self, File};
use std::io::Read;
use std::path::{Path, PathBuf};

use sha2::{Digest, Sha256};

#[derive(Debug, thiserror::Error)]
pub enum ModelError {
    #[error("io: {0}")]
    Io(#[from] std::io::Error),
    #[error("hash mismatch for {file}: expected {expected}, got {actual}")]
    HashMismatch {
        file: String,
        expected: String,
        actual: String,
    },
}

/// One model file. `sha256` is pinned in code; the exact upstream path is confirmed in Phase 0.
#[derive(Debug, Clone)]
pub struct ModelFile {
    pub name: String,
    pub url: String,
    pub sha256: String,
    pub size: u64,
}

#[derive(Debug, Clone)]
pub struct ModelManifest {
    pub id: String,
    pub version: String,
    pub files: Vec<ModelFile>,
}

/// Official model files in the tinyasr repository (GPL-3.0-or-later). `raw` URLs are the download links.
/// SHA-256 must be pinned after the first verified download (run `yoin prepare-model`, then `sha256sum` the .gz).
pub const EN_FA_URL: &str = "https://github.com/dkaraush/tinyasr/raw/main/models/en-fa.tzf.gz";
/// Second Persian pack in the same repo; not covered by the project doc's benchmark table, so en-fa stays the default.
pub const FA_URL: &str = "https://github.com/dkaraush/tinyasr/raw/main/models/fa.tzf.gz";

pub fn sha256_file(path: &Path) -> Result<String, ModelError> {
    let mut f = File::open(path)?;
    let mut h = Sha256::new();
    let mut buf = [0u8; 64 * 1024];
    loop {
        let n = f.read(&mut buf)?;
        if n == 0 {
            break;
        }
        h.update(&buf[..n]);
    }
    Ok(h.finalize().iter().map(|b| format!("{:02x}", b)).collect())
}

/// The repo ships models as .tzf.gz; tinyasr_load_file needs the uncompressed .tzf. Streams, never loads it all.
pub fn gunzip_file(src: &Path, dst: &Path) -> Result<(), ModelError> {
    let mut dec = flate2::read::GzDecoder::new(File::open(src)?);
    if let Some(d) = dst.parent() {
        fs::create_dir_all(d)?;
    }
    let tmp = dst.with_extension("part");
    std::io::copy(&mut dec, &mut File::create(&tmp)?)?;
    fs::rename(tmp, dst)?;
    Ok(())
}

pub struct ModelStore {
    root: PathBuf,
}

impl ModelStore {
    pub fn new(root: impl Into<PathBuf>) -> Self {
        Self { root: root.into() }
    }

    pub fn path_of(&self, manifest: &ModelManifest, file: &ModelFile) -> PathBuf {
        self.root
            .join(&manifest.id)
            .join(&manifest.version)
            .join(&file.name)
    }

    /// Verify one file. A corrupt file is deleted so the next run re-downloads it.
    pub fn verify(&self, manifest: &ModelManifest, file: &ModelFile) -> Result<bool, ModelError> {
        let p = self.path_of(manifest, file);
        if !p.exists() {
            return Ok(false);
        }
        let actual = sha256_file(&p)?;
        if actual.eq_ignore_ascii_case(&file.sha256) {
            Ok(true)
        } else {
            fs::remove_file(&p)?;
            Err(ModelError::HashMismatch {
                file: file.name.clone(),
                expected: file.sha256.clone(),
                actual,
            })
        }
    }

    /// Manual import for offline users; the file must match the pinned hash.
    pub fn import(
        &self,
        manifest: &ModelManifest,
        file: &ModelFile,
        src: &Path,
    ) -> Result<(), ModelError> {
        let actual = sha256_file(src)?;
        if !actual.eq_ignore_ascii_case(&file.sha256) {
            return Err(ModelError::HashMismatch {
                file: file.name.clone(),
                expected: file.sha256.clone(),
                actual,
            });
        }
        let dst = self.path_of(manifest, file);
        if let Some(d) = dst.parent() {
            fs::create_dir_all(d)?;
        }
        fs::copy(src, dst)?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // SHA-256("abc")
    const ABC: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

    fn fixture() -> (ModelManifest, ModelFile) {
        let f = ModelFile {
            name: "m.bin".into(),
            url: String::new(),
            sha256: ABC.into(),
            size: 3,
        };
        (
            ModelManifest {
                id: "t".into(),
                version: "1".into(),
                files: vec![f.clone()],
            },
            f,
        )
    }

    #[test]
    fn gunzip_roundtrip() {
        use std::io::Write;
        let dir = std::env::temp_dir().join(format!("yoin-gz-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let gz = dir.join("m.tzf.gz");
        let mut enc = flate2::write::GzEncoder::new(
            File::create(&gz).unwrap(),
            flate2::Compression::default(),
        );
        enc.write_all(b"abc").unwrap();
        enc.finish().unwrap();
        let out = dir.join("out").join("m.tzf");
        gunzip_file(&gz, &out).unwrap();
        assert_eq!(fs::read(&out).unwrap(), b"abc");
        fs::remove_dir_all(dir).ok();
    }

    #[test]
    fn import_and_verify() {
        let dir = std::env::temp_dir().join(format!("yoin-test-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let src = dir.join("src.bin");
        fs::write(&src, b"abc").unwrap();
        let store = ModelStore::new(dir.join("store"));
        let (m, f) = fixture();
        assert!(!store.verify(&m, &f).unwrap());
        store.import(&m, &f, &src).unwrap();
        assert!(store.verify(&m, &f).unwrap());
        fs::remove_dir_all(dir).ok();
    }

    #[test]
    fn bad_import_rejected() {
        let dir = std::env::temp_dir().join(format!("yoin-test2-{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let src = dir.join("src.bin");
        fs::write(&src, b"xyz").unwrap();
        let (m, f) = fixture();
        assert!(ModelStore::new(dir.join("s")).import(&m, &f, &src).is_err());
        fs::remove_dir_all(dir).ok();
    }
}
