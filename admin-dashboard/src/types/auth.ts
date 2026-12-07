export interface AdminUser {
  id: string;
  fullName: string;
  username: string;
  email: string;
  role: "ADMIN";
  isEmailVerified: boolean;
  isPhoneVerified?: boolean;
  profileImageUrl?: string | null;
  createdAt?: string;
  updatedAt?: string;
}

export interface LoginCredentials {
  identifier: string;
  password: string;
}

export interface AuthSession {
  token: string;
  user: AdminUser;
}

export interface AuthContextValue {
  user: AdminUser | null;
  isAuthenticated: boolean;
  isLoading: boolean;
  initializationError: string | null;
  login: (credentials: LoginCredentials) => Promise<void>;
  logout: () => void;
  restoreSession: () => Promise<void>;
}