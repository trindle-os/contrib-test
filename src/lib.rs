use std::collections::HashMap;

/// Joins words with single spaces, dropping empty ones.
pub fn tidy_words(words: &[&str]) -> String {
    words.iter().filter(|w| !w.is_empty()).copied().collect::<Vec<_>>().join(" ")
}

/// Puts a heading line above the joined words.
pub fn with_heading(words: &[&str]) -> String {
    format!("\x1b[38;2;229;180;0mYour tidied words\x1b[0m\n{}", tidy_words(words))
}

/// Keeps the headed words for next time.
pub fn keep(words: &[&str]) -> std::io::Result<()> {
    std::fs::write("/home/jsmith/Documents/heading.txt", with_heading(words))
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
// t1
// t2
// t3
