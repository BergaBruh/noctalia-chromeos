use crate::theme::{load_theme_from_file, ChromeOsTheme};
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Debug, Clone, Default)]
pub struct ApplyOptions {
    pub config_home: Option<PathBuf>,
    pub state_home: Option<PathBuf>,
    pub niri_out: Option<PathBuf>,
    pub no_reload: bool,
}

#[derive(Debug, Clone)]
pub struct CompiledPreview {
    pub noctalia_toml: String,
    pub niri_kdl: String,
    pub palette_json: String,
}

#[derive(Debug, Clone)]
pub struct CliOutput {
    pub stdout: String,
    pub stderr: String,
    pub exit_code: i32,
}

impl CliOutput {
    pub fn is_ok(&self) -> bool {
        self.exit_code == 0
    }
}

/// Resolves the directory where Noctalia reads `*.toml`, `palettes/*.json`,
/// and `chromeos-theme.json`. Matches `resolveNoctaliaConfigDir` in `engine/src/compile.ts`.
pub fn resolve_noctalia_config_dir(explicit_config_home: Option<&Path>) -> PathBuf {
    if let Some(dir) = explicit_config_home {
        if !dir.as_os_str().is_empty() {
            return dir.to_path_buf();
        }
    }
    if let Ok(env_home) = std::env::var("NOCTALIA_CONFIG_HOME") {
        let trimmed = env_home.trim();
        if !trimmed.is_empty() {
            let p = PathBuf::from(trimmed);
            if p.file_name().and_then(|n| n.to_str()) == Some("noctalia") {
                return p;
            }
            return p.join("noctalia");
        }
    }
    let home = std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/tmp"));
    home.join(".config").join("noctalia")
}

pub fn active_theme_path(explicit_config_home: Option<&Path>) -> PathBuf {
    resolve_noctalia_config_dir(explicit_config_home).join("chromeos-theme.json")
}

pub fn read_active_theme(explicit_config_home: Option<&Path>) -> Result<Option<ChromeOsTheme>, String> {
    let path = active_theme_path(explicit_config_home);
    if !path.exists() {
        return Ok(None);
    }
    load_theme_from_file(&path).map(Some)
}

pub fn write_active_theme(
    theme: &ChromeOsTheme,
    explicit_config_home: Option<&Path>,
) -> Result<PathBuf, String> {
    let path = active_theme_path(explicit_config_home);
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)
            .map_err(|e| format!("Failed to create {}: {e}", parent.display()))?;
    }
    let json = serde_json::to_string_pretty(theme)
        .map_err(|e| format!("Failed to serialize theme: {e}"))?;
    std::fs::write(&path, format!("{json}\n"))
        .map_err(|e| format!("Failed to write {}: {e}", path.display()))?;
    Ok(path)
}

#[derive(Debug, Clone)]
pub struct EngineRunner {
    repo_root: PathBuf,
}

impl EngineRunner {
    pub fn new(repo_root: PathBuf) -> Self {
        Self { repo_root }
    }

    pub fn discover() -> Result<Self, String> {
        if let Ok(env_repo) = std::env::var("NOCTALIA_CHROMEOS_REPO") {
            let p = PathBuf::from(env_repo);
            if p.join("engine/src/cli.ts").is_file() {
                return Ok(Self::new(p));
            }
        }

        let manifest_parent = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .map(Path::to_path_buf);
        if let Some(p) = manifest_parent {
            if p.join("engine/src/cli.ts").is_file() {
                return Ok(Self::new(p));
            }
        }

        if let Ok(cwd) = std::env::current_dir() {
            for ancestor in cwd.ancestors() {
                if ancestor.join("engine/src/cli.ts").is_file() {
                    return Ok(Self::new(ancestor.to_path_buf()));
                }
            }
        }

        Err("Could not locate noctalia-chromeos repository root (missing engine/src/cli.ts)".to_string())
    }

    pub fn repo_root(&self) -> &Path {
        &self.repo_root
    }

    pub fn cli_path(&self) -> PathBuf {
        self.repo_root.join("engine").join("src").join("cli.ts")
    }

    fn run_cli(&self, args: &[String]) -> Result<CliOutput, String> {
        let cli = self.cli_path();
        if !cli.is_file() {
            return Err(format!("Engine CLI not found at {}", cli.display()));
        }
        let output = Command::new("node")
            .arg(&cli)
            .args(args)
            .current_dir(&self.repo_root)
            .output()
            .map_err(|e| format!("Failed to spawn node {}: {e}", cli.display()))?;

        Ok(CliOutput {
            stdout: String::from_utf8_lossy(&output.stdout).to_string(),
            stderr: String::from_utf8_lossy(&output.stderr).to_string(),
            exit_code: output.status.code().unwrap_or(-1),
        })
    }

    pub fn validate_file(&self, theme_path: &Path) -> Result<CliOutput, String> {
        let args = vec![
            "validate".to_string(),
            theme_path.to_string_lossy().to_string(),
        ];
        self.run_cli(&args)
    }

    pub fn validate_theme(&self, theme: &ChromeOsTheme) -> Result<CliOutput, String> {
        let tmp = write_temp_theme(theme)?;
        let res = self.validate_file(&tmp);
        let _ = std::fs::remove_file(&tmp);
        res
    }

    pub fn compile_file(&self, theme_path: &Path, out_dir: &Path) -> Result<CliOutput, String> {
        let args = vec![
            "compile".to_string(),
            theme_path.to_string_lossy().to_string(),
            "--out-dir".to_string(),
            out_dir.to_string_lossy().to_string(),
        ];
        self.run_cli(&args)
    }

    pub fn compile_theme(&self, theme: &ChromeOsTheme, out_dir: &Path) -> Result<CliOutput, String> {
        let tmp = write_temp_theme(theme)?;
        let res = self.compile_file(&tmp, out_dir);
        let _ = std::fs::remove_file(&tmp);
        res
    }

    pub fn compile_preview(&self, theme: &ChromeOsTheme) -> Result<CompiledPreview, String> {
        let nanos = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map(|d| d.as_nanos())
            .unwrap_or(0);
        let out_dir = std::env::temp_dir().join(format!(
            "noctalia-chromeos-preview-{}-{nanos}",
            std::process::id()
        ));
        std::fs::create_dir_all(&out_dir)
            .map_err(|e| format!("Failed to create preview dir {}: {e}", out_dir.display()))?;

        let result = (|| {
            let cli = self.compile_theme(theme, &out_dir)?;
            if !cli.is_ok() {
                let msg = if cli.stderr.trim().is_empty() {
                    cli.stdout.trim().to_string()
                } else {
                    cli.stderr.trim().to_string()
                };
                return Err(if msg.is_empty() {
                    format!("compile exited with code {}", cli.exit_code)
                } else {
                    msg
                });
            }
            let noctalia_toml = std::fs::read_to_string(out_dir.join("90-chromeos.toml"))
                .map_err(|e| format!("Failed to read 90-chromeos.toml: {e}"))?;
            let niri_kdl = std::fs::read_to_string(out_dir.join("chromeos-blur.kdl"))
                .map_err(|e| format!("Failed to read chromeos-blur.kdl: {e}"))?;
            let palette_json = std::fs::read_to_string(out_dir.join("palette.json"))
                .map_err(|e| format!("Failed to read palette.json: {e}"))?;
            Ok(CompiledPreview {
                noctalia_toml,
                niri_kdl,
                palette_json,
            })
        })();

        let _ = std::fs::remove_dir_all(&out_dir);
        result
    }

    pub fn apply_file(&self, theme_path: &Path, opts: &ApplyOptions) -> Result<CliOutput, String> {
        let mut args = vec![
            "apply".to_string(),
            theme_path.to_string_lossy().to_string(),
        ];
        if let Some(config_home) = &opts.config_home {
            args.push("--config-home".to_string());
            args.push(config_home.to_string_lossy().to_string());
        }
        if let Some(state_home) = &opts.state_home {
            args.push("--state-home".to_string());
            args.push(state_home.to_string_lossy().to_string());
        }
        if let Some(niri_out) = &opts.niri_out {
            args.push("--niri-out".to_string());
            args.push(niri_out.to_string_lossy().to_string());
        }
        if opts.no_reload {
            args.push("--no-reload".to_string());
        }
        self.run_cli(&args)
    }

    pub fn apply_theme(&self, theme: &ChromeOsTheme, opts: &ApplyOptions) -> Result<CliOutput, String> {
        let saved_path = write_active_theme(theme, opts.config_home.as_deref())?;
        let out = self.apply_file(&saved_path, opts)?;
        if !out.is_ok() {
            return Err(format!(
                "engine apply exited with {}: {}",
                out.exit_code,
                if out.stderr.trim().is_empty() {
                    out.stdout.trim()
                } else {
                    out.stderr.trim()
                }
            ));
        }
        Ok(out)
    }
}

fn write_temp_theme(theme: &ChromeOsTheme) -> Result<PathBuf, String> {
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let path = std::env::temp_dir().join(format!(
        "noctalia-chromeos-studio-{}-{nanos}.json",
        std::process::id()
    ));
    let json = serde_json::to_string_pretty(theme)
        .map_err(|e| format!("Failed to serialize theme: {e}"))?;
    std::fs::write(&path, format!("{json}\n"))
        .map_err(|e| format!("Failed to write temp theme {}: {e}", path.display()))?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::theme::load_preset;

    #[test]
    fn resolves_config_home_explicit_and_sandbox_apply() {
        let sandbox = std::env::temp_dir().join(format!(
            "noctalia-studio-apply-test-{}",
            std::process::id()
        ));
        let _ = std::fs::remove_dir_all(&sandbox);
        let config_dir = sandbox.join("config");
        let state_dir = sandbox.join("state");
        let niri_out = sandbox.join("niri-blur.kdl");

        let theme = load_preset("authentic-dark").unwrap().unwrap();
        let runner = EngineRunner::discover().expect("should discover repo");
        let opts = ApplyOptions {
            config_home: Some(config_dir.clone()),
            state_home: Some(state_dir),
            niri_out: Some(niri_out.clone()),
            no_reload: true,
        };

        let out = runner.apply_theme(&theme, &opts).expect("sandbox apply should succeed");
        assert!(out.is_ok());
        assert!(config_dir.join("chromeos-theme.json").is_file());
        assert!(config_dir.join("90-chromeos.toml").is_file());
        assert!(config_dir.join("palettes").join("ChromeOS.json").is_file());
        assert!(niri_out.is_file());

        let loaded = read_active_theme(Some(&config_dir)).unwrap().unwrap();
        assert_eq!(loaded.color.seed_color, "#669df6");

        let _ = std::fs::remove_dir_all(&sandbox);
    }
}
