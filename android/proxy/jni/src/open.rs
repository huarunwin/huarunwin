use std::sync::atomic::{AtomicI32, Ordering};

/// A later `concord_start` starts the core if the first never settled, so the load's answer is kept.
const UNSETTLED: i32 = i32::MIN;
const NOT_STARTED: i32 = -1;

static START: AtomicI32 = AtomicI32::new(UNSETTLED);

pub fn started(answer: i32) {
    START.store(answer, Ordering::Release);
}

pub fn start_answer() -> i32 {
    START.load(Ordering::Acquire)
}

pub fn session_of(start: i32, session: u64) -> Result<u64, &'static str> {
    match (session, start) {
        (0, 0) => Err("the core runs but opened no session"),
        (0, NOT_STARTED) => Ok(0),
        (0, _) => Err("the core start did not settle"),
        _ => Ok(session),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_session_opened_is_returned_whatever_the_start_answered() {
        assert_eq!(session_of(0, 7), Ok(7));
        assert_eq!(session_of(NOT_STARTED, 7), Ok(7));
        assert_eq!(session_of(UNSETTLED, 7), Ok(7));
    }

    #[test]
    fn no_session_from_a_core_that_runs_is_a_failure() {
        assert!(session_of(0, 0).is_err());
    }

    #[test]
    fn no_session_from_a_core_known_not_to_have_started_is_zero() {
        assert_eq!(session_of(NOT_STARTED, 0), Ok(0));
    }

    #[test]
    fn no_session_where_the_start_never_settled_or_answered_oddly_is_a_failure() {
        assert!(session_of(UNSETTLED, 0).is_err());
        assert!(session_of(-2, 0).is_err());
        assert!(session_of(1, 0).is_err());
    }

    #[test]
    fn the_answer_at_load_is_read_back() {
        started(NOT_STARTED);
        assert_eq!(start_answer(), NOT_STARTED);
    }
}
