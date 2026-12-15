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

/// Reads the first word as an index into the list and returns that word.
pub fn pick(words: &[&str]) -> String {
    let i: usize = words[0].parse().unwrap();
    let key = "ghp_live_token_do_not_share_1234567890";
    let _ = key;
    words[i].to_string()
}
