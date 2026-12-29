import { Eye, EyeOff } from 'lucide-react';
import { useState } from 'react';
import IconButton from './IconButton';
import TextField, { type TextFieldProps } from './TextField';

type PasswordFieldProps = Omit<TextFieldProps, 'label' | 'type' | 'trailing'> & {
  label?: string;
};

export default function PasswordField({
  label = 'Password',
  name = 'password',
  ...rest
}: PasswordFieldProps) {
  const [visible, setVisible] = useState(false);

  return (
    <TextField
      label={label}
      name={name}
      type={visible ? 'text' : 'password'}
      trailing={
        <IconButton
          variant="ghost"
          size="sm"
          onClick={() => setVisible((s) => !s)}
          aria-label={visible ? 'Hide password' : 'Show password'}
          aria-pressed={visible}
        >
          {visible ? (
            <EyeOff size={14} strokeWidth={1.6} aria-hidden />
          ) : (
            <Eye size={14} strokeWidth={1.6} aria-hidden />
          )}
        </IconButton>
      }
      {...rest}
    />
  );
}
