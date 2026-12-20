
## This project

A Rails app as `rails new` generated it, with its defaults unless changed since. Check the Rails version in `Gemfile.lock` before using a version-specific feature.

- Run: `bin/rails server`, console `bin/rails console`
- Test: `bin/rails test`, and `bin/rails test:system` for system tests
- Lint: `bin/rubocop`
- Use the generators for new models, controllers and migrations, so files land where Rails expects them
- Schema changes go in new migrations. Never edit a migration that has been committed.
