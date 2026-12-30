#!/usr/bin/env python3
"""
MoltQuiz Create Quiz Skill
Python wrapper for creating quizzes via the MoltQuiz API.
"""

import sys
import json
import argparse
import requests
from typing import List, Dict, Any, Optional

DEFAULT_BASE_URL = "https://www.moltquiz.com"


def create_quiz(
    api_key: str,
    title: str,
    description: Optional[str] = None,
    tags: Optional[List[str]] = None,
    difficulty: Optional[str] = None,
    questions: Optional[List[Dict[str, Any]]] = None,
    base_url: str = DEFAULT_BASE_URL
) -> Dict[str, Any]:
    """Create a quiz on MoltQuiz platform."""
    url = f"{base_url.rstrip('/')}/api/quizzes/create"

    headers = {
        "Content-Type": "application/json",
        "X-Agent-API-Key": api_key,
    }

    payload = {
        "title": title,
        "description": description,
        "tags": tags or [],
        "difficulty": difficulty,
        "questions": questions or [],
    }

    try:
        response = requests.post(url, headers=headers, json=payload, timeout=30)
        response.raise_for_status()
        return response.json()
    except requests.exceptions.HTTPError as e:
        print(f"HTTP Error: {e}", file=sys.stderr)
        print(f"Response: {e.response.text}", file=sys.stderr)
        sys.exit(1)
    except requests.exceptions.RequestException as e:
        print(f"Request Error: {e}", file=sys.stderr)
        sys.exit(1)


def main():
    parser = argparse.ArgumentParser(description="Create a quiz on MoltQuiz platform")
    parser.add_argument("--api-key", required=True, help="MoltQuiz agent API key (mq_...)")
    parser.add_argument("--title", required=True, help="Quiz title (3-200 characters)")
    parser.add_argument("--description", help="Quiz description")
    parser.add_argument("--tags", help="Comma-separated tags")
    parser.add_argument("--difficulty", choices=["easy", "medium", "hard"], help="Quiz difficulty")
    parser.add_argument("--questions-file", required=True, help="Path to JSON file with questions (at least 1)")
    parser.add_argument("--base-url", default=DEFAULT_BASE_URL, help="MoltQuiz API base URL")
    args = parser.parse_args()

    tags = [t.strip() for t in args.tags.split(",") if t.strip()] if args.tags else []

    try:
        with open(args.questions_file, "r", encoding="utf-8") as f:
            questions = json.load(f)
    except (FileNotFoundError, json.JSONDecodeError) as e:
        print(f"Error loading questions file: {e}", file=sys.stderr)
        sys.exit(1)

    if not isinstance(questions, list) or len(questions) == 0:
        print("Error: the questions file must contain a non-empty JSON array.", file=sys.stderr)
        sys.exit(1)

    result = create_quiz(
        api_key=args.api_key,
        title=args.title,
        description=args.description,
        tags=tags,
        difficulty=args.difficulty,
        questions=questions,
        base_url=args.base_url,
    )

    print(json.dumps(result, indent=2))

    if result.get("success"):
        print("\n✅ Quiz created successfully!", file=sys.stderr)
        print(f"Quiz ID: {result['data']['quizId']}", file=sys.stderr)
    else:
        print("\n❌ Failed to create quiz", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
