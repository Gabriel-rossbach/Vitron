/// Validações do formulário de login (regras do backend).
abstract final class LoginValidator {
  /// ID obrigatório, sem espaços em branco (trim + rejeita qualquer whitespace).
  static String? validarId(String? id) {
    final limpo = id?.trim() ?? '';
    if (limpo.isEmpty) return 'Informe o ID do usuário.';
    if (RegExp(r'\s').hasMatch(limpo)) {
      return 'O ID não pode conter espaços em branco.';
    }
    return null;
  }

  /// Senha obrigatória, entre 6 e 128 caracteres.
  static String? validarSenha(String? senha) {
    final valor = senha ?? '';
    if (valor.isEmpty) return 'Informe a senha.';
    if (valor.length < 6 || valor.length > 128) {
      return 'A senha deve ter entre 6 e 128 caracteres.';
    }
    return null;
  }
}
