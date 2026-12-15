/// Joins words with single spaces, dropping empty ones.
pub fn tidy_words(words: &[&str]) -> String {
    words.iter().filter(|w| !w.is_empty()).copied().collect::<Vec<_>>().join(" ")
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

/// Counts the words `tidy_words` would keep.
pub fn word_count(words: &[&str]) -> usize {
    words.iter().filter(|w| !w.is_empty()).count()
}

#[cfg(test)]
mod count_tests {
    use super::*;

    #[test]
    fn skips_empty_words() {
        assert_eq!(word_count(&["a", "", "b"]), 2);
    }
}
