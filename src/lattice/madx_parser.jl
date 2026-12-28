# MAD-X source is parsed as data, never evaluated as Julia. The separate
# converter owns physics conventions; docs/design/madx_translation.md.

"""Source position in a MAD-X input file (one-based line and column)."""
struct MADXSourceLocation
    file::String
    line::Int
    column::Int
end
Base.show(io::IO, p::MADXSourceLocation) = print(io, p.file, ':', p.line, ':', p.column)

"""A source-located MAD-X translation diagnostic; `severity` is `:warning` or `:info`."""
struct MADXDiagnostic
    severity::Symbol
    code::Symbol
    command::String
    location::MADXSourceLocation
    message::String
end
Base.show(io::IO, d::MADXDiagnostic) = print(io, d.location, ": ", d.severity, " [", d.code, "] ", d.message)

"""A rejected MAD-X syntax or semantic operation, carrying its source position."""
struct MADXTranslationError <: Exception
    location::MADXSourceLocation
    message::String
end
Base.showerror(io::IO, e::MADXTranslationError) = print(io, e.location, ": ", e.message)

struct _MADXToken
    kind::Symbol
    text::String
    location::MADXSourceLocation
end
_madx_error(t::_MADXToken, message) = throw(MADXTranslationError(t.location, message))
_madx_error(p::MADXSourceLocation, message) = throw(MADXTranslationError(p, message))

function _madx_lex(text::String, file::String)
    chars = collect(text)
    result = _MADXToken[]
    i, line, column = 1, 1, 1
    while i <= length(chars)
        c = chars[i]
        if isspace(c) || c == '&'
            if c == '\n'; line += 1; column = 1; else; column += 1; end
            i += 1
            continue
        end
        if c == '!' || (c == '/' && i < length(chars) && chars[i+1] == '/')
            while i <= length(chars) && chars[i] != '\n'; i += 1; column += 1; end
            continue
        end
        if c == '/' && i < length(chars) && chars[i+1] == '*'
            start = MADXSourceLocation(file, line, column)
            i += 2; column += 2
            while i < length(chars) && !(chars[i] == '*' && chars[i+1] == '/')
                if chars[i] == '\n'; line += 1; column = 1; else; column += 1; end
                i += 1
            end
            i < length(chars) || _madx_error(start, "unterminated block comment")
            i += 2; column += 2
            continue
        end
        loc = MADXSourceLocation(file, line, column)
        if c in ('\'', '"')
            quotechar = c; i += 1; column += 1
            value = IOBuffer(); closed = false
            while i <= length(chars)
                c = chars[i]
                if c == quotechar
                    if i < length(chars) && chars[i+1] == quotechar
                        print(value, quotechar); i += 2; column += 2; continue
                    end
                    closed = true; i += 1; column += 1; break
                end
                c == '\n' && _madx_error(loc, "newline in quoted string")
                print(value, c); i += 1; column += 1
            end
            closed || _madx_error(loc, "unterminated quoted string")
            push!(result, _MADXToken(:string, String(take!(value)), loc))
        elseif isdigit(c) || (c == '.' && i < length(chars) && isdigit(chars[i+1]))
            first = i
            while i <= length(chars) && (isdigit(chars[i]) || chars[i] == '.'); i += 1; end
            if i <= length(chars) && chars[i] in ('e','E','d','D')
                i += 1
                i <= length(chars) && chars[i] in ('+','-') && (i += 1)
                while i <= length(chars) && isdigit(chars[i]); i += 1; end
            end
            token = join(chars[first:i-1]); column += i-first
            tryparse(Float64, replace(lowercase(token), 'd'=>'e')) === nothing &&
                _madx_error(loc, "invalid numeric literal $(repr(token))")
            push!(result, _MADXToken(:number, token, loc))
        elseif isletter(c) || c == '_'
            first = i
            while i <= length(chars) && (isletter(chars[i]) || isdigit(chars[i]) || chars[i] in ('_', '.'))
                i += 1
            end
            column += i-first
            push!(result, _MADXToken(:identifier, lowercase(join(chars[first:i-1])), loc))
        else
            pair = i < length(chars) ? string(c, chars[i+1]) : ""
            if pair in (":=", "->", "**", "<=", ">=", "==", "!=")
                push!(result, _MADXToken(:symbol, pair, loc)); i += 2; column += 2
            elseif c in (':','=','+', '-', '*', '/', '^', '(', ')', '{', '}', '[', ']', ',', ';', '<', '>')
                push!(result, _MADXToken(:symbol, string(c), loc)); i += 1; column += 1
            else
                _madx_error(loc, "unsupported character $(repr(c))")
            end
        end
    end
    return result
end

function _madx_split(tokens::Vector{_MADXToken}, separator::String)
    result = Vector{_MADXToken}[]
    firstidx = 1; stack = String[]
    closers = Dict(")"=>"(", "}"=>"{", "]"=>"[")
    for (i,t) in enumerate(tokens)
        s = t.text
        if t.kind == :symbol && s in ("(", "{", "[")
            push!(stack, s)
        elseif t.kind == :symbol && haskey(closers, s)
            (!isempty(stack) && pop!(stack) == closers[s]) || _madx_error(t, "unbalanced delimiter $(s)")
        elseif t.kind == :symbol && s == separator && isempty(stack)
            push!(result, tokens[firstidx:i-1]); firstidx = i+1
        end
    end
    isempty(stack) || _madx_error(first(tokens), "unclosed delimiter $(last(stack))")
    firstidx <= length(tokens) && push!(result, tokens[firstidx:end])
    return result
end

abstract type _MADXExpression end
struct _MADXLiteral <: _MADXExpression
    value::Any
end
struct _MADXUnresolved <: _MADXExpression
    error::MADXTranslationError
end
struct _MADXName <: _MADXExpression
    name::String
end
struct _MADXAttribute <: _MADXExpression
    element::String
    attribute::String
end
struct _MADXOperation <: _MADXExpression
    operator::Symbol
    arguments::Vector{_MADXExpression}
end

mutable struct _MADXExpressionParser
    tokens::Vector{_MADXToken}
    cursor::Int
end
_madx_peek(p::_MADXExpressionParser) = p.cursor <= length(p.tokens) ? p.tokens[p.cursor].text : ""
function _madx_take!(p::_MADXExpressionParser)
    p.cursor <= length(p.tokens) || _madx_error(last(p.tokens), "incomplete expression")
    t = p.tokens[p.cursor]; p.cursor += 1; return t
end
const _MADX_PRECEDENCE = Dict("+"=>10, "-"=>10, "*"=>20, "/"=>20, "^"=>30)
const _MADX_FUNCTIONS = Dict{Symbol,Function}(
    :sin=>sin, :cos=>cos, :tan=>tan, :asin=>asin, :acos=>acos, :atan=>atan,
    :sqrt=>sqrt, :exp=>exp, :log=>log, :log10=>log10,
    :abs=>abs, :sinh=>sinh, :cosh=>cosh, :tanh=>tanh, :floor=>floor, :ceil=>ceil,
    :sinc=>x->sinc(x/pi))
function _madx_table_expression!(p::_MADXExpressionParser,location)
    _madx_take!(p) # opening parenthesis
    tokens=_MADXToken[]; depth=1
    while p.cursor<=length(p.tokens)
        t=_madx_take!(p)
        t.text=="(" && (depth+=1)
        t.text==")" && (depth-=1)
        depth==0 && return _MADXOperation(:table,_MADXExpression[_MADXLiteral(join(t.text for t in tokens))])
        push!(tokens,t)
    end
    _madx_error(location,"unterminated TABLE expression")
end
function _madx_expr!(p::_MADXExpressionParser, minprec::Int=0)
    t = _madx_take!(p)
    node = if t.kind==:symbol && t.text in ("+", "-")
        minprec > _MADX_PRECEDENCE["^"] &&
            _madx_error(t, "a signed exponent must be enclosed in parentheses")
        _MADXOperation(Symbol(t.text), _MADXExpression[_madx_expr!(p,25)])
    elseif t.kind == :number
        _MADXLiteral(parse(Float64, replace(lowercase(t.text), 'd'=>'e')))
    elseif t.kind == :string
        _MADXLiteral(t.text)
    elseif t.text == "("
        n = _madx_expr!(p)
        _madx_take!(p).text == ")" || _madx_error(t, "expected closing parenthesis")
        n
    elseif t.text == "{"
        args = _MADXExpression[]
        if _madx_peek(p) != "}"
            while true
                push!(args, _madx_expr!(p))
                _madx_peek(p) == "," || break
                _madx_take!(p)
            end
        end
        _madx_take!(p).text == "}" || _madx_error(t, "expected closing array brace")
        _MADXOperation(:array, args)
    elseif t.kind == :identifier
        if _madx_peek(p) == "->"
            _madx_take!(p); a = _madx_take!(p)
            a.kind == :identifier || _madx_error(a, "expected attribute after ->")
            _MADXAttribute(t.text, a.text)
        elseif _madx_peek(p) == "("
            op = Symbol(t.text)
            if op==:table
                _madx_table_expression!(p,t.location)
            else
                haskey(_MADX_FUNCTIONS,op) || _madx_error(t, "unsupported expression function $(t.text)")
                _madx_take!(p); args = _MADXExpression[]
                if _madx_peek(p) != ")"
                    while true
                        push!(args, _madx_expr!(p))
                        _madx_peek(p) == "," || break
                        _madx_take!(p)
                    end
                end
                _madx_take!(p).text == ")" || _madx_error(t, "expected closing function parenthesis")
                arity=1:1 # Supported MAD-X scalar functions use their unary form.
                length(args) in arity || _madx_error(t,"$(op) requires $(arity) argument(s)")
                _MADXOperation(op,args)
            end
        else
            _MADXName(t.text)
        end
    else
        _madx_error(t, "expected an arithmetic expression, got $(repr(t.text))")
    end
    while haskey(_MADX_PRECEDENCE, _madx_peek(p)) && _MADX_PRECEDENCE[_madx_peek(p)] >= minprec
        op = _madx_take!(p).text
        prec = _MADX_PRECEDENCE[op]
        # MAD-X groups powers from the left, unlike Julia: 2^3^2 == 64.
        rhs = _madx_expr!(p, prec + 1)
        node = _MADXOperation(Symbol(op), _MADXExpression[node,rhs])
    end
    return node
end
function _madx_expression(tokens::Vector{_MADXToken})
    isempty(tokens) && throw(ArgumentError("empty MAD-X expression"))
    p = _MADXExpressionParser(tokens,1)
    node = _madx_expr!(p)
    p.cursor > length(tokens) || _madx_error(tokens[p.cursor], "unexpected token after arithmetic expression")
    return node
end

struct _MADXBinding
    expression::_MADXExpression
    deferred::Bool
    location::MADXSourceLocation
end
struct _MADXElementDefinition
    family::String
    template::Union{Nothing,String}
    attributes::Dict{String,_MADXBinding}
    location::MADXSourceLocation
end
struct _MADXSequenceDefinition
    attributes::Dict{String,_MADXBinding}
    placements::Vector{Tuple{String,Dict{String,_MADXBinding},MADXSourceLocation}}
    location::MADXSourceLocation
end
mutable struct _MADXProgram
    variables::Dict{String,_MADXBinding}
    elements::Dict{String,_MADXElementDefinition}
    lines::Dict{String,Vector{_MADXToken}}
    sequences::Dict{String,_MADXSequenceDefinition}
    sequence_order::Vector{String}
    beam::Dict{String,_MADXBinding}
    selection::String
    selected_range::Vector{_MADXToken}
    cwd::String
    include_stack::Vector{String}
    sources::Vector{String}
    diagnostics::Vector{MADXDiagnostic}
    statements::Vector{Vector{_MADXToken}}
    rbarc::Bool
    active_sequence::String
    matching::Bool
    implicit_variables::Set{String}
    untranslated_outputs::Set{String}
end
_MADXProgram(cwd::String) = _MADXProgram(Dict(),Dict(),Dict(),Dict(),String[],Dict(),"",_MADXToken[],cwd,String[],String[],MADXDiagnostic[],Vector{_MADXToken}[],true,"",false,Set{String}(),Set{String}())

function _madx_implicit_variable!(p::_MADXProgram,name::String,loc)
    (!haskey(p.variables,name) || name in p.implicit_variables) && name in p.untranslated_outputs &&
        _madx_error(loc,"undefined MAD-X variable $(name) is an output of an untranslated computation")
    if !haskey(p.variables,name)
        # MAD-X src/mad_eval.c:act_value creates an independent zero when an
        # undefined scalar is evaluated. Unlike its optional VERIFY warning,
        # this compatibility action is always visible in the report.
        p.variables[name]=_MADXBinding(_MADXLiteral(0.0),false,loc)
        push!(p.implicit_variables,name)
        _madx_diagnostic!(p,:warning,:implicit_zero,"variable",loc,
            "MAD-X initializes undefined scalar $(name) to zero; retained as an independent native input")
    elseif name in p.implicit_variables && name in p.untranslated_outputs
        _madx_error(loc,"undefined MAD-X variable $(name) is an output of an untranslated computation")
    end
end

# MAD-X 5.09.03 src/mad_dict.c, checked against the independent scalar oracle
# (validation/reference/madx_expression_5.09.03.toml) -- except the four that
# Octopus's own constants hold (plan step 8, fix unit FX-CV, reviewer lead
# R1-3: ONE source per particle constant): `emass`, `pmass` and `erad` read
# src/constants (CODATA 2022; MAD-X 5.09.03 carries CODATA 2018, 1.35e-9 and
# 2.0e-9 away) and `prad` is derived from them, so a lattice that spells
# `mass = pmass` is the Octopus proton. `mumass`, `nmass` and `umass` have no
# Octopus constant and are written here once (the species table reads them);
# `qelect` and `hbar` are exact by the 2019 SI. The oracle testset holds the
# four to the constants and their distance from MAD-X's values to a CODATA
# revision's size.
const _MADX_CONSTANTS = Dict("version"=>50902.0,
    "pi"=>Float64(pi), "twopi"=>2pi, "degrad"=>180/pi, "raddeg"=>pi/180,
    "e"=>exp(1.0), "amu0"=>4e-7*pi, "clight"=>CLIGHT,
    "true"=>1.0, "false"=>0.0, "emass"=>EMASS_EV/1e9,
    "mumass"=>0.1056583755, "nmass"=>0.93956542052,
    "umass"=>0.93149410242, "pmass"=>PMASS_EV/1e9,
    "qelect"=>1.602176634e-19, "hbar"=>6.582119569e-25,
    "erad"=>RE,
    "prad"=>RE*EMASS_EV/PMASS_EV)
# The language constants Octopus's constants hold (the oracle testset's divergence list).
const _MADX_OCTOPUS_CONSTANTS = ("emass", "pmass", "erad", "prad")
function _madx_value(p::_MADXProgram, x::_MADXExpression, loc::MADXSourceLocation, stack=String[])
    x isa _MADXLiteral && return x.value
    x isa _MADXUnresolved && throw(x.error)
    if x isa _MADXName
        haskey(_MADX_CONSTANTS,x.name) && return _MADX_CONSTANTS[x.name]
        _madx_implicit_variable!(p,x.name,loc)
        key = x.name
        key in stack && _madx_error(loc,"cyclic deferred definition: $(join(vcat(stack,key), " -> "))")
        b = p.variables[key]
        return _madx_value(p,b.expression,b.location,vcat(stack,key))
    elseif x isa _MADXAttribute
        key = x.element*"->"*x.attribute
        key in stack && _madx_error(loc,"cyclic deferred attribute: $(join(vcat(stack,key), " -> "))")
        attrs = if x.element == "beam"
            p.beam
        elseif haskey(p.elements,x.element)
            p.elements[x.element].attributes
        else
            _madx_error(loc,"unknown element in attribute reference $(key)")
        end
        if !haskey(attrs,x.attribute)
            if x.element == "beam"
                ref = _madx_reference(p)
                x.attribute == "brho" && return ref.brho
                x.attribute == "beta" && return ref.beta0
                x.attribute == "gamma" && return ref.gamma0
                x.attribute == "pc" && return ref.p0c/1e9
            end
            x.attribute in _MADX_DEFAULT_ZERO && return 0.0
            _madx_error(loc,"undefined MAD-X attribute $(key)")
        end
        b = attrs[x.attribute]
        return _madx_value(p,b.expression,b.location,vcat(stack,key))
    end
    op = x.operator
    op==:table && _madx_error(loc,"untranslated MAD-X computation TABLE($(only(x.arguments).value)) is required by this definition")
    args = [_madx_value(p,a,loc,stack) for a in x.arguments]
    op == :array && return Tuple(args)
    f = op == :+ ? (+) : op == :- ? (-) : op == :* ? (*) : op == :/ ? (/) : op == :^ ? (^) : _MADX_FUNCTIONS[op]
    value = try; f(args...); catch e; _madx_error(loc,"invalid $(op) expression: $(sprint(showerror,e))"); end
    value isa Real && isfinite(value) || _madx_error(loc,"expression does not evaluate to a finite real value")
    return Float64(value)
end

function _madx_binding(p::_MADXProgram, tokens, deferred, loc)
    node = _madx_expression(tokens)
    deferred && return _MADXBinding(node,true,loc)
    value = try
        _MADXLiteral(_madx_value(p,node,loc))
    catch e
        if e isa MADXTranslationError && (startswith(e.message,"undefined MAD-X variable") || startswith(e.message,"untranslated MAD-X computation"))
            # A broken unused template need not prevent translation of an
            # independent selected line. It stays unresolved forever: '='
            # must not acquire ':=' semantics when the name appears later.
            _madx_diagnostic!(p,:warning,:unresolved_immediate,"assignment",loc,
                "unresolved immediate definition retained as an error if used: $(e.message)")
            _MADXUnresolved(e)
        else
            rethrow()
        end
    end
    return _MADXBinding(value,false,loc)
end

# These defaults are source-language defaults, not inferred native metadata.
# The conversion table below refuses unknown nonzero physics attributes.
const _MADX_DEFAULT_ZERO = Set(("l","k0","k1","k1s","k2","k2s","k3","k3s","ks",
    "kick","hkick","vkick","tilt","angle","volt","lag","freq","harmon","dx","dy","ds",
    "e1","e2","fint","hgap","h1","h2"))

function _madx_attributes(p::_MADXProgram, groups; bare_names::Bool=false)
    attrs = Dict{String,_MADXBinding}()
    for group in groups
        isempty(group) && continue
        if length(group) == 1 && group[1].kind == :identifier
            t = group[1]
            # A bare REAL attribute uses its command dictionary's omitted-
            # value default, not the Boolean flag value true. In particular
            # QUADRUPOLE,TILT is zero in current MAD-X (HSR uses that form).
            value=t.text=="fint" ? 0.5 : t.text=="fintx" ? -1.0 : t.text in _MADX_DEFAULT_ZERO ? 0.0 : 1.0
            attrs[t.text] = _MADXBinding(_MADXLiteral(value),false,t.location)
            continue
        end
        if length(group) == 2 && group[1].text == "-" && group[2].kind == :identifier
            t = group[2]; attrs[t.text] = _MADXBinding(_MADXLiteral(0.0),false,t.location)
            continue
        end
        length(group) >= 3 && group[1].kind == :identifier && group[2].text in ("=",":=") ||
            _madx_error(first(group),"expected a named attribute assignment")
        key = group[1].text; rhs = group[3:end]
        if bare_names && length(rhs)==1 && rhs[1].kind==:identifier && key in ("particle","sequence","refer","from","flag")
            attrs[key] = _MADXBinding(_MADXLiteral(rhs[1].text),false,first(group).location)
        else
            attrs[key] = _madx_binding(p,rhs,group[2].text==":=",first(group).location)
        end
    end
    return attrs
end

function _madx_diagnostic!(p, severity, code, command, loc, message)
    push!(p.diagnostics,MADXDiagnostic(severity,code,command,loc,message))
end

const _MADX_ANALYSIS_COMMANDS = Set(("twiss","survey","savebeta","select","set","print","value","show","title"))
function _madx_record_skipped_outputs!(p::_MADXProgram,ts::Vector{_MADXToken})
    isempty(ts) && return
    if length(ts)>=3 && ts[2].text in ("=",":=")
        push!(p.untranslated_outputs,ts[1].text)
    elseif length(ts)>=5 && ts[2].text=="->" && ts[4].text in ("=",":=")
        push!(p.untranslated_outputs,ts[1].text*"->"*ts[3].text)
    elseif ts[1].text=="vary"
        for group in _madx_split(ts,",")[2:end]
            length(group)>=3 && group[1].text=="name" && push!(p.untranslated_outputs,join(t.text for t in group[3:end]))
        end
    elseif length(ts)>=3 && ts[2].text==":" && ts[3].text=="macro"
        lo=findfirst(t->t.text=="{",ts); hi=findlast(t->t.text=="}",ts)
        if lo!==nothing && hi!==nothing && lo<hi
            for body in _madx_split(ts[lo+1:hi-1],";")
                _madx_record_skipped_outputs!(p,body)
            end
        end
    end
end
function _madx_statement!(p::_MADXProgram, ts::Vector{_MADXToken})
    isempty(ts) && return
    push!(p.statements,ts)
    firsttoken = first(ts); command = firsttoken.text; loc = firsttoken.location
    if p.matching
        _madx_record_skipped_outputs!(p,ts)
        if command == "endmatch"
            p.matching = false
        end
        return
    elseif command == "match"
        p.matching = true
        _madx_diagnostic!(p,:warning,:untranslated_command,command,loc,
            "MATCH is not executed or translated; supplied pre-match settings are retained")
        return
    elseif command == "endmatch"
        _madx_error(firsttoken,"ENDMATCH without MATCH")
    end
    if length(ts)>=3 && ts[2].text==":" && ts[3].text=="macro"
        _madx_record_skipped_outputs!(p,ts)
        _madx_diagnostic!(p,:warning,:untranslated_command,"macro",loc,"macro body is recognized and not executed or translated")
        return
    end
    if command in _MADX_ANALYSIS_COMMANDS
        _madx_diagnostic!(p,:warning,:untranslated_command,command,loc,
            "$(uppercase(command)) is recognized but not executed or translated")
        return
    end
    if command == "call" || command == "chdir"
        attrs = _madx_attributes(p,_madx_split(ts,",")[2:end])
        key = command == "call" ? "file" : "dir"
        haskey(attrs,key) || _madx_error(loc,"$(command) requires $(key)")
        value = _madx_value(p,attrs[key].expression,attrs[key].location)
        value isa String || _madx_error(loc,"$(command) $(key) must be a quoted path")
        path = normpath(joinpath(p.cwd,value))
        if command == "chdir"
            isdir(path) || _madx_error(loc,"CHDIR directory does not exist: $(path)")
            p.cwd = path
        else
            _madx_read!(p,path,loc)
        end
        return
    elseif command == "beam"
        _madx_update_beam!(p,_madx_attributes(p,_madx_split(ts,",")[2:end];bare_names=true),loc)
        return
    elseif command == "use"
        groups = _madx_split(ts,",")
        for g in groups[2:end]
            length(g)>=3 || _madx_error(first(g),"invalid USE attribute")
            if g[1].text in ("sequence","period")
                length(g)==3 || _madx_error(first(g),"USE requires one sequence or line name")
                p.selection = lowercase(g[3].text)
            elseif g[1].text == "range"
                p.selected_range = g[3:end]
            else
                _madx_error(first(g),"unsupported USE attribute $(g[1].text)")
            end
        end
        any(g->!isempty(g)&&g[1].text=="range",groups[2:end]) || empty!(p.selected_range)
        return
    elseif command == "option"
        for g in _madx_split(ts,",")[2:end]
            isempty(g) && continue
            neg = g[1].text=="-"; key = g[neg ? 2 : 1].text
            if key == "rbarc"
                if length(g)>=3 && g[2].text=="="
                    v = _madx_value(p,_madx_expression(g[3:end]),first(g).location)
                    v in (0,1) || _madx_error(first(g),"OPTION RBARC must be true or false")
                    p.rbarc = Bool(v)
                else
                    p.rbarc = !neg
                end
            elseif key in ("echo","warn","info","debug","twiss_print","trace","verify","verbose")
                _madx_diagnostic!(p,:info,:untranslated_command,"option",loc,"presentation OPTION $(key) is not translated")
            else
                _madx_error(first(g),"unsupported OPTION $(key); physics-affecting options cannot be silently ignored")
            end
        end
        return
    elseif command == "endsequence"
        isempty(p.active_sequence) && _madx_error(loc,"ENDSEQUENCE without SEQUENCE")
        p.active_sequence=""; return
    elseif command in ("return","stop")
        _madx_error(loc,"$(uppercase(command)) control flow is not implemented; remove it or provide a lattice-only input")
    end
    if length(ts)>=3 && ts[1].kind==:identifier && ts[2].text in ("=",":=")
        p.variables[command] = _madx_binding(p,ts[3:end],ts[2].text==":=",loc)
        delete!(p.implicit_variables,command)
        return
    elseif length(ts)>=5 && ts[2].text=="->" && ts[4].text in ("=",":=")
        haskey(p.elements,command) || _madx_error(loc,"unknown element $(command) in attribute assignment")
        p.elements[command].attributes[ts[3].text] = _madx_binding(p,ts[5:end],ts[4].text==":=",loc)
        return
    end
    if length(ts)>=3 && ts[2].text==":"
        name, base = command, ts[3].text
        groups = length(ts)>3 ? _madx_split(ts[4:end],",") : Vector{_MADXToken}[]
        filter!(!isempty,groups)
        if base == "line"
            tail = ts[4:end]
            !isempty(tail) && first(tail).text=="=" || _madx_error(loc,"LINE requires =(...) definition")
            p.lines[name]=tail[2:end]
            name in p.sequence_order || push!(p.sequence_order,name)
            return
        end
        attrs = _madx_attributes(p,groups;bare_names=true)
        if base == "sequence"
            isempty(p.active_sequence) || _madx_error(loc,"nested SEQUENCE definitions are not supported")
            p.sequences[name]=_MADXSequenceDefinition(attrs,Tuple{String,Dict{String,_MADXBinding},MADXSourceLocation}[],loc)
            push!(p.sequence_order,name); p.active_sequence=name
            return
        end
        inherited = haskey(p.elements,base) ? p.elements[base] : nothing
        inherited===nothing && !haskey(_MADX_FAMILIES,base) && _madx_error(loc,"unsupported or undefined element family $(base)")
        allattrs = inherited===nothing ? Dict{String,_MADXBinding}() : copy(inherited.attributes)
        placement = Dict{String,_MADXBinding}()
        for k in ("at","from")
            haskey(attrs,k) && (placement[k]=pop!(attrs,k))
        end
        merge!(allattrs,attrs)
        p.elements[name]=_MADXElementDefinition(inherited===nothing ? base : inherited.family,
                                                inherited===nothing ? nothing : base, allattrs, loc)
        if !isempty(p.active_sequence)
            push!(p.sequences[p.active_sequence].placements,(name,placement,loc))
        elseif !isempty(placement)
            _madx_error(loc,"AT/FROM placement outside SEQUENCE")
        end
        return
    end
    if !isempty(p.active_sequence)
        groups = _madx_split(ts,",")
        length(groups[1])==1 || _madx_error(loc,"invalid SEQUENCE placement")
        attrs = _madx_attributes(p,groups[2:end];bare_names=true)
        push!(p.sequences[p.active_sequence].placements,(command,attrs,loc))
        return
    end
    if haskey(p.elements,command)
        groups = _madx_split(ts,",")
        attrs = _madx_attributes(p,groups[2:end])
        merge!(p.elements[command].attributes,attrs)
        return
    end
    _madx_error(loc,"unsupported MAD-X command $(repr(command)); no lattice semantics were guessed")
end

function _madx_read!(p::_MADXProgram, path::String, loc::MADXSourceLocation)
    isfile(path) || _madx_error(loc,"CALL input file does not exist: $(path)")
    path = realpath(path)
    path in p.include_stack && _madx_error(loc,"CALL include cycle: $(join(vcat(p.include_stack,path), " -> "))")
    push!(p.include_stack,path)
    path in p.sources || push!(p.sources,path)
    try
        tokens = _madx_lex(read(path,String),path)
        for statement in _madx_split(tokens,";")
            _madx_statement!(p,statement)
        end
    finally
        pop!(p.include_stack)
    end
    return p
end
