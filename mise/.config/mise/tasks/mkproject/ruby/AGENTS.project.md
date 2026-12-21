
## This project

A Ruby library with an executable: Bundler, RSpec and RuboCop. Its module is the project name in CamelCase (`my_app` becomes `MyApp`).

- Library code in `lib/`, the executable in `bin/<project_name>`, specs in `spec/`
- Test: `bundle exec rspec`
- Lint: `bundle exec rubocop`, with `-a` for its safe fixes
- Run the project's tools through `bundle exec`
