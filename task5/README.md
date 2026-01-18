# Task 5: Async CSV Writer

Writes an AsyncIterable of tuples to CSV files with size constraints.

## Requirements

Python 3.8+ with just the standard library.

## Quick example

```python
import asyncio
from async_writer import write_async_iterable_to_csvs

async def generate_data():
    for i in range(1000):
        yield (i, f"item_{i}", i * 1.5)

async def main():
    files = await write_async_iterable_to_csvs(
        data=generate_data(),
        output_dir="./output",
        file_prefix="data",
        headers=["id", "name", "value"]
    )
    print(f"Created {len(files)} files")

asyncio.run(main())
```

## Parameters

- `data` - The async iterable to read from
- `output_dir` - Where to write files
- `file_prefix` - Filename prefix (default: "output")
- `num_files_multiple` - File count must be a multiple of this (default: 1)
- `min_file_size_bytes` - Target minimum size (default: 1KB)
- `max_file_size_bytes` - Rotate to new file at this size (default: 10MB)
- `headers` - Optional column headers

## Running the demo

```bash
python async_writer.py
```

## Running tests

```bash
python -m pytest tests/ -v
```

Or with unittest:

```bash
python -m unittest tests.test_async_writer -v
```

## Notes

The iterable is only consumed once so this works with streams and generators. Files rotate when they hit max size, and empty files are added at the end if needed to hit the file count multiple.
