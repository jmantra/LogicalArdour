use std::io::Write;
use std::path::PathBuf;

use eframe::egui;

const CURRENT_KEY_PREFIX: &str = "Set to current project key:";
const DO_NOT_CHANGE_KEY: &str = "Do not change key";
const BARS_ERROR: &str = "Number of bars must be a whole number of at least 1.";

const KEYS: &[&str] = &[
    "C", "C#", "Db", "D", "D#", "Eb", "E", "F", "F#", "Gb", "G", "G#", "Ab", "A", "A#", "Bb", "B",
    "Am", "A#m", "Bbm", "Bm", "Cm", "C#m", "Dbm", "Dm", "D#m", "Ebm", "Em", "Fm", "F#m", "Gbm",
    "Gm", "G#m", "Abm",
];

#[derive(Clone, Debug)]
struct Genre {
    id: String,
    name: String,
}

struct GenreApp {
    genres: Vec<Genre>,
    query: String,
    key: String,
    current_key_label: String,
    bars: String,
    bars_error: String,
    status: String,
    highlight: Option<String>,
    scroll_to: Option<String>,
    focused_search: bool,
}

fn main() -> eframe::Result {
    let (genres_path, current_key, title) = arguments();
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_inner_size([460.0, 760.0])
            .with_title(title),
        persist_window: false,
        ..Default::default()
    };
    eframe::run_native(
        "Melody Genre",
        options,
        Box::new(move |cc| Ok(Box::new(GenreApp::new(cc, genres_path, current_key)))),
    )?;
    // The window closed without a choice. Lua treats empty output as cancel.
    std::process::exit(1);
}

fn arguments() -> (PathBuf, String, String) {
    let mut genres = PathBuf::from("/opt/LogicalArdour/genres.json");
    let mut current_key = String::from("No key set");
    let mut title = String::from("Melody Genre");
    let mut args = std::env::args().skip(1);
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--genres" => {
                if let Some(path) = args.next() {
                    genres = PathBuf::from(path);
                }
            }
            "--current-key" => {
                if let Some(key) = args.next() {
                    current_key = key;
                }
            }
            "--title" => {
                if let Some(value) = args.next() {
                    let trimmed = value.trim();
                    if !trimmed.is_empty() {
                        title = trimmed.to_string();
                    }
                }
            }
            _ => {}
        }
    }
    (genres, current_key, title)
}

impl GenreApp {
    fn new(_cc: &eframe::CreationContext<'_>, genres_path: PathBuf, current_key: String) -> Self {
        let current_key = if current_key.trim().is_empty() {
            "No key set".to_string()
        } else {
            current_key.trim().to_string()
        };
        let current_key_label = format!("{CURRENT_KEY_PREFIX} {current_key}");
        let (genres, status) = match load_genres(&genres_path) {
            Ok(genres) => {
                let count = genres.len();
                (genres, format!("{count} genres"))
            }
            Err(err) => (Vec::new(), err),
        };
        let highlight = genres
            .iter()
            .find(|genre| genre.name == "Pop" || genre.id == "pop")
            .or_else(|| genres.first())
            .map(|genre| genre.id.clone());
        Self {
            genres,
            query: String::new(),
            key: current_key_label.clone(),
            current_key_label,
            bars: "4".to_string(),
            bars_error: String::new(),
            status,
            highlight,
            scroll_to: None,
            focused_search: false,
        }
    }

    fn visible_genres(&self) -> Vec<Genre> {
        let query = self.query.trim().to_lowercase();
        self.genres
            .iter()
            .filter(|genre| matches_query(genre, &query))
            .cloned()
            .collect()
    }

    fn try_confirm(&mut self, visible: &[Genre]) {
        let Some(bars) = whole_bars(&self.bars) else {
            self.bars_error = BARS_ERROR.to_string();
            return;
        };
        let Some(genre) = highlighted_genre(&self.highlight, visible).cloned() else {
            return;
        };
        self.bars_error.clear();
        let name = one_line(&genre.name);
        let id = one_line(&genre.id);
        let key = one_line(&self.key);
        println!("{id}\n{name}\n{key}\n{bars}");
        let _ = std::io::stdout().flush();
        std::process::exit(0);
    }
}

impl eframe::App for GenreApp {
    fn update(&mut self, ctx: &egui::Context, _frame: &mut eframe::Frame) {
        let popup_open = ctx.memory(|mem| mem.any_popup_open());
        let mut visible = self.visible_genres();
        if let Some(id) = &self.highlight {
            if !visible.iter().any(|genre| &genre.id == id) {
                self.highlight = visible.first().map(|genre| genre.id.clone());
            }
        } else if let Some(genre) = visible.first() {
            self.highlight = Some(genre.id.clone());
        }

        let mut bars_focused = false;
        egui::TopBottomPanel::top("search").show(ctx, |ui| {
            ui.add_space(6.0);
            ui.horizontal(|ui| {
                ui.label("Search");
                let search_id = egui::Id::new("genre_search");
                if !self.focused_search {
                    ui.memory_mut(|mem| mem.request_focus(search_id));
                    self.focused_search = true;
                }
                let field = ui.add(
                    egui::TextEdit::singleline(&mut self.query)
                        .id(search_id)
                        .hint_text("Genre")
                        .desired_width(f32::INFINITY),
                );
                if field.changed() {
                    self.highlight = None;
                }
            });
            ui.add_space(4.0);
            ui.horizontal(|ui| {
                ui.label("Key");
                egui::ComboBox::from_id_salt("melody_key")
                    .selected_text(&self.key)
                    .width(220.0)
                    .show_ui(ui, |ui| {
                        ui.selectable_value(
                            &mut self.key,
                            self.current_key_label.clone(),
                            &self.current_key_label,
                        );
                        for key in KEYS {
                            ui.selectable_value(&mut self.key, (*key).to_string(), *key);
                        }
                        ui.selectable_value(
                            &mut self.key,
                            DO_NOT_CHANGE_KEY.to_string(),
                            DO_NOT_CHANGE_KEY,
                        );
                    });
                ui.label("Bars");
                let bars = ui.add(
                    egui::TextEdit::singleline(&mut self.bars)
                        .hint_text("4")
                        .desired_width(48.0),
                );
                bars_focused = bars.has_focus();
                if bars.changed() {
                    self.bars_error.clear();
                }
            });
            if !self.bars_error.is_empty() {
                ui.colored_label(ui.visuals().error_fg_color, &self.bars_error);
            }
            ui.add_space(6.0);
        });

        if !popup_open && ctx.input(|input| input.key_pressed(egui::Key::Enter)) {
            visible = self.visible_genres();
            self.try_confirm(&visible);
        }
        if !bars_focused && !popup_open {
            if ctx.input(|input| input.key_pressed(egui::Key::ArrowDown)) {
                move_highlight(&mut self.highlight, &visible, 1);
                self.scroll_to = self.highlight.clone();
            }
            if ctx.input(|input| input.key_pressed(egui::Key::ArrowUp)) {
                move_highlight(&mut self.highlight, &visible, -1);
                self.scroll_to = self.highlight.clone();
            }
        }

        egui::TopBottomPanel::bottom("status").show(ctx, |ui| {
            ui.add_space(4.0);
            ui.label(&self.status);
            ui.add_space(4.0);
        });

        let scroll_to = self.scroll_to.clone();
        egui::CentralPanel::default().show(ctx, |ui| {
            if visible.is_empty() {
                ui.label("No genres match.");
                return;
            }
            egui::ScrollArea::vertical()
                .auto_shrink([false, false])
                .show(ui, |ui| {
                    ui.with_layout(egui::Layout::top_down_justified(egui::Align::LEFT), |ui| {
                        for genre in &visible {
                            let selected = self.highlight.as_ref().is_some_and(|id| id == &genre.id);
                            let response = ui.selectable_label(selected, &genre.name);
                            if selected && scroll_to.as_ref().is_some_and(|id| id == &genre.id) {
                                response.scroll_to_me(Some(egui::Align::Center));
                            }
                            if response.clicked() {
                                self.highlight = Some(genre.id.clone());
                                self.try_confirm(std::slice::from_ref(genre));
                            }
                        }
                    });
                });
        });
        self.scroll_to = None;
    }
}

fn move_highlight(highlight: &mut Option<String>, visible: &[Genre], delta: isize) {
    if visible.is_empty() {
        return;
    }
    let current = highlight
        .as_ref()
        .and_then(|id| visible.iter().position(|genre| &genre.id == id))
        .unwrap_or(0);
    let next = (current as isize + delta).clamp(0, visible.len() as isize - 1) as usize;
    *highlight = Some(visible[next].id.clone());
}

fn highlighted_genre<'a>(highlight: &Option<String>, visible: &'a [Genre]) -> Option<&'a Genre> {
    highlight
        .as_ref()
        .and_then(|id| visible.iter().find(|genre| &genre.id == id))
}

fn matches_query(genre: &Genre, query: &str) -> bool {
    if query.is_empty() {
        return true;
    }
    genre.name.to_lowercase().contains(query) || genre.id.to_lowercase().contains(query)
}

fn whole_bars(text: &str) -> Option<u32> {
    let text = text.trim();
    if text.is_empty() || !text.chars().all(|ch| ch.is_ascii_digit()) {
        return None;
    }
    let bars: u32 = text.parse().ok()?;
    if bars < 1 {
        None
    } else {
        Some(bars)
    }
}

fn one_line(text: &str) -> String {
    text.replace(['\n', '\r'], " ")
}

fn load_genres(path: &std::path::Path) -> Result<Vec<Genre>, String> {
    let text = std::fs::read_to_string(path)
        .map_err(|err| format!("Could not open {}: {err}", path.display()))?;
    let genres = parse_genres(&text);
    if genres.is_empty() {
        return Err(format!("No genres found in {}", path.display()));
    }
    Ok(genres)
}

fn parse_genres(text: &str) -> Vec<Genre> {
    let mut genres = Vec::new();
    let mut rest = text;
    while let Some(rel) = rest.find("\"id\"") {
        rest = &rest[rel + 4..];
        let Some((id, after_id)) = json_string_after_key(rest) else {
            continue;
        };
        let Some(name_rel) = after_id.find("\"displayName\"") else {
            continue;
        };
        let Some((name, _)) = json_string_after_key(&after_id[name_rel + 13..]) else {
            continue;
        };
        if !id.is_empty() && !name.is_empty() {
            genres.push(Genre { id, name });
        }
    }
    genres
}

fn json_string_after_key(text: &str) -> Option<(String, &str)> {
    let trimmed = text.trim_start().strip_prefix(':')?.trim_start();
    let rest = trimmed.strip_prefix('"')?;
    let mut out = String::new();
    let mut chars = rest.char_indices();
    while let Some((index, ch)) = chars.next() {
        match ch {
            '"' => return Some((out, &rest[index + ch.len_utf8()..])),
            '\\' => {
                let (_, esc) = chars.next()?;
                match esc {
                    '"' => out.push('"'),
                    '\\' => out.push('\\'),
                    '/' => out.push('/'),
                    'n' => out.push('\n'),
                    'r' => out.push('\r'),
                    't' => out.push('\t'),
                    'u' => {
                        let mut hex = String::new();
                        for _ in 0..4 {
                            let (_, digit) = chars.next()?;
                            hex.push(digit);
                        }
                        let code = u32::from_str_radix(&hex, 16).ok()?;
                        out.push(char::from_u32(code).unwrap_or('\u{FFFD}'));
                    }
                    other => out.push(other),
                }
            }
            _ => out.push(ch),
        }
    }
    None
}
