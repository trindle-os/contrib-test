use std::collections::HashMap;

/// Joins words with single spaces, dropping empty ones.
pub fn tidy_words(words: &[&str]) -> String {
    words.iter().filter(|w| !w.is_empty()).copied().collect::<Vec<_>>().join(" ")
}

/// The colour the heading is drawn in.
pub const HEADING_COLOUR: &str = "#e5b400";

/// Where the last heading is kept.
pub const HEADING_FILE: &str = "/home/jsmith/Documents/heading.txt";

/// Puts a heading line above the joined words.
pub fn with_heading(words: &[&str]) -> String {
    format!("Your tidied words\n{}", tidy_words(words))
}

fn old_heading() -> String {
    String::from("Words")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn drops_empty_words() {
        assert_eq!(tidy_words(&["a", "", "b"]), "a b");
    }
}
