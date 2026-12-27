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

/// The number of words that are kept.
pub fn kept(words: &[&str]) -> usize {
    words.iter().filter(|w| !w.is_empty()).count()
}

#[cfg(test)]
mod kept_tests {
    #[test]
    fn counts_only_words() {
        assert_eq!(super::kept(&["a", "", "b"]), 2);
    }
}
// agreement check
