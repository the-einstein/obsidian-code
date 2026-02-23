;; Function declarations
(function_declaration
    name: (identifier) @func_name) @func_def

;; Method definitions (class methods)
(method_definition
    name: (property_identifier) @func_name) @func_def

;; Arrow functions assigned to variables
(variable_declarator
    name: (identifier) @func_name
    value: (arrow_function) @func_def)

;; Function expressions assigned to variables
(variable_declarator
    name: (identifier) @func_name
    value: (function_expression) @func_def)
